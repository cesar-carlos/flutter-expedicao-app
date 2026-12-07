import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_success.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';

class DeleteItemSeparationUseCase {
  final StockShortagePendingGuard? shortageGuard;
  static const String _deleteFailedCode = 'DELETE_FAILED';
  static const String _updateFailedCode = 'UPDATE_FAILED';

  final BasicRepository<SeparateItemModel> _separateItemRepository;
  final BasicRepository<SeparationItemModel> _separationItemRepository;
  final BasicRepository<SeparateModel> _separateRepository;
  final IUserSessionService _userSessionService;

  DeleteItemSeparationUseCase({
    this.shortageGuard,
    required BasicRepository<SeparateItemModel> separateItemRepository,
    required BasicRepository<SeparationItemModel> separationItemRepository,
    required BasicRepository<SeparateModel> separateRepository,
    required IUserSessionService userSessionService,
  }) : _separateItemRepository = separateItemRepository,
       _separationItemRepository = separationItemRepository,
       _separateRepository = separateRepository,
       _userSessionService = userSessionService;

  Future<Result<DeleteItemSeparationSuccess>> call(DeleteItemSeparationParams params) async {
    try {
      final validationResult = await _validateRequest(params);
      if (validationResult != null) return validationResult;

      await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque);
      final separationItem = await _findSeparationItem(params);
      if (separationItem == null) {
        return failure(DataFailure.notFound('Item de separação'));
      }

      if (separationItem.situacao == ExpeditionItemSituation.quebraEstoque) {
        final user = (await _userSessionService.loadUserSession())?.userSystemModel;
        if (user == null || user.codUsuario != separationItem.codSeparador) {
          return Failure(BusinessFailure(message: 'Somente o autor pode cancelar esta falta.'));
        }
        try {
          final deleted = await _separationItemRepository.delete(separationItem);
          if (deleted.isEmpty) {
            return Failure(
              DataFailure(message: 'Cancelamento não confirmado. Recarregue o carrinho antes de tentar novamente.'),
            );
          }
          return Success(DeleteItemSeparationSuccess(deletedSeparationItem: separationItem, deletedQuantity: 0));
        } catch (error) {
          // Consulta pela chave real: nunca reinserir QE ou repetir delete automaticamente.
          final persisted = await _findSeparationItem(params);
          if (persisted == null) {
            return Success(DeleteItemSeparationSuccess(deletedSeparationItem: separationItem, deletedQuantity: 0));
          }
          rethrow;
        }
      }
      final separateItem = await _findSeparateItem(separationItem);
      if (separateItem == null) {
        return failure(DataFailure.notFound('Item base para o produto ${separationItem.codProduto}'));
      }

      final separate = await _findSeparate(params);
      if (separate == null) {
        return failure(DataFailure.notFound('Separação'));
      }

      if (separate.situacao != ExpeditionSituation.separando) {
        return failure(BusinessFailure.invalidState('Separação não está em situação de separando'));
      }

      return await _executeTransactionalOperation(params, separationItem, separateItem);
    } on DataError catch (e) {
      return failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      return failure(UnknownFailure.fromException(e));
    } catch (e) {
      // Bug H: catch generico para `Error`s (NullCheckOperator, etc.)
      return failure(UnknownFailure(message: 'Erro inesperado: $e'));
    }
  }

  Future<Result<DeleteItemSeparationSuccess>?> _validateRequest(DeleteItemSeparationParams params) async {
    if (!params.isValid) {
      final errors = params.validationErrors;
      return failure(ValidationFailure.fromErrors(errors));
    }

    final appUser = await _userSessionService.loadUserSession();
    if (appUser?.userSystemModel == null) {
      return failure(AuthFailure.unauthenticated());
    }

    return null;
  }

  Future<Result<DeleteItemSeparationSuccess>> _executeTransactionalOperation(
    DeleteItemSeparationParams params,
    SeparationItemModel separationItem,
    SeparateItemModel separateItem,
  ) async {
    try {
      final deletedItems = await _separationItemRepository.delete(separationItem);
      if (deletedItems.isEmpty) {
        return failure(DataFailure(message: 'Falha ao excluir item de separação', code: _deleteFailedCode));
      }

      final newQuantity = separateItem.quantidadeSeparacao - separationItem.quantidade;
      final clampedQuantity = newQuantity.clamp(0.0, separateItem.quantidade);
      final updatedItem = separateItem.copyWith(quantidadeSeparacao: clampedQuantity);

      try {
        final updatedItems = await _separateItemRepository.update(updatedItem);
        if (updatedItems.isEmpty) {
          // Bug G: rollback do delete (re-insert) se update da quantidade
          // falhar. Sem isso, o item ficava deletado mas o separateItem
          // mantinha quantidade antiga, gerando inconsistencia.
          await _rollbackSeparationItemDeletion(originalItem: separationItem);
          return failure(DataFailure(message: 'Falha ao atualizar quantidade de separação', code: _updateFailedCode));
        }

        return success(
          DeleteItemSeparationSuccess.create(
            deletedSeparationItem: deletedItems.first,
            updatedSeparateItem: updatedItems.first,
            deletedQuantity: separationItem.quantidade,
          ),
        );
      } catch (e) {
        // Bug G: rollback do delete se a segunda etapa lancar
        await _rollbackSeparationItemDeletion(originalItem: separationItem);
        rethrow;
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Bug G: rollback best-effort — re-insere o item deletado se a
  /// atualizacao da quantidade falhar. Erros silenciados (so logam).
  Future<void> _rollbackSeparationItemDeletion({required SeparationItemModel originalItem}) async {
    try {
      await _separationItemRepository.insert(originalItem);
    } catch (e, stackTrace) {
      AppLogger.warning(
        'Falha no rollback do delete de item de separacao — estado pode estar inconsistente',
        tag: 'DeleteItemSeparationUseCase',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<SeparationItemModel?> _findSeparationItem(DeleteItemSeparationParams params) async {
    try {
      final separationItems = await _separationItemRepository.select(
        QueryBuilder()
            .equals('CodEmpresa', params.codEmpresa)
            .equals('CodSepararEstoque', params.codSepararEstoque)
            .equals('Item', params.item),
      );

      return separationItems.isNotEmpty ? separationItems.first : null;
    } catch (e) {
      rethrow;
    }
  }

  Future<SeparateItemModel?> _findSeparateItem(SeparationItemModel separationItem) async {
    final separateItems = await _separateItemRepository.select(
      QueryBuilder()
          .equals('CodEmpresa', separationItem.codEmpresa)
          .equals('CodSepararEstoque', separationItem.codSepararEstoque)
          .equals('CodProduto', separationItem.codProduto),
    );

    return _pickSeparateItem(separateItems, separationItem);
  }

  SeparateItemModel? _pickSeparateItem(List<SeparateItemModel> separateItems, SeparationItemModel separationItem) {
    if (separateItems.isEmpty) {
      return null;
    }
    for (final item in separateItems) {
      if (item.item == separationItem.item) {
        return item;
      }
    }
    return separateItems.first;
  }

  Future<SeparateModel?> _findSeparate(DeleteItemSeparationParams params) async {
    try {
      final separates = await _separateRepository.select(
        QueryBuilder().equals('CodEmpresa', params.codEmpresa).equals('CodSepararEstoque', params.codSepararEstoque),
      );

      return separates.isNotEmpty ? separates.first : null;
    } catch (e) {
      rethrow;
    }
  }
}
