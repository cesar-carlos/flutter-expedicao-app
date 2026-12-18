import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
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
  final EditPermission? beginEdit;
  final int Function()? generation;
  final GuardCartItems? guardItems;
  final StockShortagePendingGuard? shortageGuard;
  static const String _deleteFailedCode = 'DELETE_FAILED';
  static const String _balanceFailedCode = 'BALANCE_READ_FAILED';

  final BasicRepository<SeparateItemModel> _separateItemRepository;
  final BasicRepository<SeparationItemModel> _separationItemRepository;
  final BasicRepository<SeparateModel> _separateRepository;
  final IUserSessionService _userSessionService;

  DeleteItemSeparationUseCase({
    this.beginEdit,
    this.generation,
    this.guardItems,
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
      final allowed = beginEdit?.call(params.codEmpresa, params.codSepararEstoque);
      final initial = generation?.call();
      if (!params.isValid) return failure(ValidationFailure.fromErrors(params.validationErrors));
      final session = await _userSessionService.loadUserSession();
      final operator = session?.userSystemModel;
      if (operator == null || (operator.codEmpresa != null && operator.codEmpresa != params.codEmpresa)) {
        return failure(AuthFailure.unauthenticated());
      }

      await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque);
      final separationItem = await _findSeparationItem(params);
      if (separationItem == null) {
        return failure(DataFailure.notFound('Item de separação'));
      }

      if (separationItem.situacao == ExpeditionItemSituation.quebraEstoque) {
        return businessFailure('A falta exige confirmação com a versão atual da marca.');
      }
      if (separationItem.situacao != ExpeditionItemSituation.separado) {
        return businessFailure('Somente leituras SP podem ser excluídas.');
      }
      if (!params.matches(separationItem)) {
        return failure(DataFailure(code: '50092', message: 'Leitura alterada. Recarregue e confirme a leitura atual.'));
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

      return await editCartItems(guardItems, params.codEmpresa, params.codSepararEstoque, () async {
        final current = await _userSessionService.loadUserSession();
        if (allowed?.call() == false ||
            initial != generation?.call() ||
            current?.codLoginApp != session?.codLoginApp ||
            current?.userSystemModel?.codUsuario != operator.codUsuario ||
            current?.userSystemModel?.codEmpresa != operator.codEmpresa) {
          return failure(AuthFailure.unauthenticated());
        }
        return _deleteScan(separationItem, separateItem);
      });
    } on AppFailure catch (e) {
      return failure(e);
    } on DataError catch (e) {
      return failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      return failure(UnknownFailure.fromException(e));
    } catch (e) {
      // Bug H: catch generico para `Error`s (NullCheckOperator, etc.)
      return failure(UnknownFailure(message: 'Erro inesperado: $e'));
    }
  }

  Future<Result<DeleteItemSeparationSuccess>> _deleteScan(SeparationItemModel scan, SeparateItemModel line) async {
    // O servidor exclui e recalcula o saldo em uma única transação.
    SeparationItemModel? receipt;
    Object? error;
    try {
      final deleted = await _separationItemRepository.delete(scan);
      if (deleted.length == 1 &&
          deleted.single.item == scan.item &&
          deleted.single.codEmpresa == scan.codEmpresa &&
          deleted.single.codSepararEstoque == scan.codSepararEstoque) {
        receipt = deleted.single;
      }
    } catch (e, stack) {
      AppLogger.warning('Exclusão sem confirmação', tag: 'DeleteItemSeparationUseCase', error: e, stackTrace: stack);
      error = e;
    }

    SeparateItemModel? current;
    try {
      current = await _findSeparateItem(scan);
    } catch (e, stack) {
      AppLogger.warning(
        'Falha ao reler saldo após exclusão',
        tag: 'DeleteItemSeparationUseCase',
        error: e,
        stackTrace: stack,
      );
    }
    if (receipt == null) {
      if (error != null) {
        final cause = AppFailure.fromCaught(error);
        return failure(
          DataFailure(
            message: 'Exclusão sem confirmação. Confira o carrinho. ${AppFailure.forUser(cause)}',
            code: cause.code ?? _deleteFailedCode,
          ),
        );
      }
      return failure(DataFailure(message: 'Exclusão sem confirmação. Confira o carrinho.', code: _deleteFailedCode));
    }
    if (current == null ||
        current.item != line.item ||
        !current.quantidadeSeparacao.isFinite ||
        current.quantidadeSeparacao < 0) {
      return failure(
        DataFailure(message: 'Exclusão confirmada. Confira o saldo antes de continuar.', code: _balanceFailedCode),
      );
    }
    return success(
      DeleteItemSeparationSuccess.create(
        deletedSeparationItem: receipt,
        updatedSeparateItem: current,
        deletedQuantity: scan.quantidade,
      ),
    );
  }

  Future<SeparationItemModel?> _findSeparationItem(DeleteItemSeparationParams params) async {
    try {
      final separationItems = await _separationItemRepository.select(
        QueryBuilder()
            .equals('CodEmpresa', params.codEmpresa)
            .equals('CodSepararEstoque', params.codSepararEstoque)
            .equals('Item', params.item),
      );

      return separationItems.length == 1 ? separationItems.single : null;
    } catch (e) {
      rethrow;
    }
  }

  Future<SeparateItemModel?> _findSeparateItem(SeparationItemModel separationItem) async {
    final separateItems = await _separateItemRepository.select(
      QueryBuilder()
          .equals('CodEmpresa', separationItem.codEmpresa)
          .equals('CodSepararEstoque', separationItem.codSepararEstoque)
          .equals('CodProduto', separationItem.codProduto)
          .equals('CodUnidadeMedida', separationItem.codUnidadeMedida)
          .allRows(),
    );

    return _pickSeparateItem(
      separateItems
          .where(
            (line) =>
                line.codEmpresa == separationItem.codEmpresa &&
                line.codSepararEstoque == separationItem.codSepararEstoque &&
                line.codProduto == separationItem.codProduto &&
                line.codUnidadeMedida == separationItem.codUnidadeMedida,
          )
          .toList(),
      separationItem,
    );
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
    return separateItems.length == 1 ? separateItems.single : null;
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
