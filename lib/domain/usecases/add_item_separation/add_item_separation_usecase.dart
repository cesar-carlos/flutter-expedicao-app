import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';

import 'package:uuid/uuid.dart';

import 'package:data7_expedicao/core/metrics/metrics_collector.dart';
import 'package:data7_expedicao/core/network/socket_operation_retry.dart';
import 'package:data7_expedicao/core/utils/app_helper.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_failure.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';

/// Use case para adicionar itens na separação de estoque
///
/// Este use case é responsável por:
/// - Validar parâmetros de entrada
/// - Verificar usuário autenticado
/// - Buscar item de separação disponível
/// - Validar quantidade disponível
/// - Inserir item na tabela separation_item
/// - Atualizar quantidade de separação na tabela separate_item
class AddItemSeparationUseCase {
  final StockShortagePendingGuard? shortageGuard;
  final BasicRepository<SeparateItemModel> _separateItemRepository;
  final BasicRepository<SeparationItemModel> _separationItemRepository;
  final IUserSessionService _userSessionService;
  final MetricsCollector? _metricsCollector;
  final SocketOperationRetry? _socketOperationRetry;
  static const _uuid = Uuid();

  AddItemSeparationUseCase({
    this.shortageGuard,
    required BasicRepository<SeparateItemModel> separateItemRepository,
    required BasicRepository<SeparationItemModel> separationItemRepository,
    required IUserSessionService userSessionService,
    MetricsCollector? metricsCollector,
    SocketOperationRetry? socketOperationRetry,
  }) : _separateItemRepository = separateItemRepository,
       _separationItemRepository = separationItemRepository,
       _userSessionService = userSessionService,
       _metricsCollector = metricsCollector,
       _socketOperationRetry = socketOperationRetry;

  /// Adiciona um item à separação
  ///
  /// [params] - Parâmetros para adição do item
  /// [userSystem] - Sistema do usuário (opcional, se não fornecido será carregado)
  ///
  /// Retorna [Result<AddItemSeparationSuccess>] com sucesso ou falha
  Future<Result<AddItemSeparationSuccess>> call(AddItemSeparationParams params, {UserSystemModel? userSystem}) async {
    final operationId = 'add_item_${_uuid.v4()}';
    final started = DateTime.now();
    _metricsCollector?.recordOperationStart(operationId);

    try {
      // 1. Validar parâmetros
      if (!params.isValid) {
        final errors = params.validationErrors;
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.invalidParams('Parâmetros inválidos: ${errors.join(', ')}'));
      }

      // 2. Verificar usuário autenticado (usar fornecido ou carregar)
      UserSystemModel user = userSystem ?? await _loadUserSystem();

      // 3. Buscar item de separação disponível (consulta pode retentar)
      final separateItem = await _findSeparateItem(params, operationId: operationId);
      if (separateItem == null) {
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.separateItemNotFound(params.codProduto));
      }

      // 4. Validar quantidade disponível
      final availableQuantity = double.parse(
        (separateItem.quantidade - separateItem.quantidadeSeparacao).toStringAsFixed(4),
      );
      if (availableQuantity < params.quantidade) {
        _recordOperationEnd(operationId, started, false);
        return failure(
          AddItemSeparationFailure.insufficientQuantity(
            requested: params.quantidade,
            available: availableQuantity,
            codProduto: params.codProduto,
          ),
        );
      }

      // 5. INSERT + UPDATE sem retry: timeout após insert gravado duplicaria item
      if (user.codEmpresa != null && user.codEmpresa != params.codEmpresa) {
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.invalidParams('Empresa da sessão divergente.'));
      }
      final result = await _writeScan(params, separateItem, operationId);
      final success = result.isSuccess();
      _recordOperationEnd(operationId, started, success);
      return result;
    } on DataError catch (e) {
      _recordOperationEnd(operationId, started, false);
      return failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      _recordOperationEnd(operationId, started, false);
      return failure(AddItemSeparationFailure.unknown(e.toString(), e));
    } catch (e) {
      // Bug H: catch generico para `Error`s (NullCheckOperator, StateError)
      // que `on Exception` nao captura, evitando crash do app.
      _recordOperationEnd(operationId, started, false);
      return failure(AddItemSeparationFailure.unknown('Erro inesperado: $e', Exception(e.toString())));
    }
  }

  void _recordOperationEnd(String operationId, DateTime started, bool success) {
    final duration = DateTime.now().difference(started);
    _metricsCollector?.recordOperationEnd(operationId, success, duration);
  }

  /// Carrega o sistema do usuário
  Future<UserSystemModel> _loadUserSystem() async {
    final appUser = await _userSessionService.loadUserSession();
    if (appUser?.userSystemModel == null) {
      throw Exception('Usuário não autenticado');
    }
    return appUser!.userSystemModel!;
  }

  Future<Result<AddItemSeparationSuccess>> _writeScan(
    AddItemSeparationParams params,
    SeparateItemModel line,
    String operationId,
  ) async {
    await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque, item: params.itemSepararEstoque);
    final scan = _createSeparationItem(params, params.codEmpresa);
    final target = line.copyWith(
      quantidadeSeparacao: double.parse((line.quantidadeSeparacao + params.quantidade).toStringAsFixed(4)),
    );
    SeparationItemModel? inserted;
    try {
      final receipt = await _separationItemRepository.insert(scan);
      if (receipt.length != 1 || !_matchesScan(receipt.single, scan)) {
        throw DataFailure(message: 'Recibo da leitura inválido.');
      }
      inserted = receipt.single;
      final updated = await _separateItemRepository.update(target);
      if (updated.length != 1 || !_matchesLine(updated.single, target)) {
        throw DataFailure(message: 'Atualização da quantidade sem confirmação.');
      }
      return success(
        AddItemSeparationSuccess.create(
          createdSeparationItem: inserted,
          updatedSeparateItem: updated.single,
          addedQuantity: params.quantidade,
        ),
      );
    } catch (error, stack) {
      AppLogger.warning(
        'Verificando leitura após falha de gravação',
        tag: 'AddItemSeparationUseCase',
        error: error,
        stackTrace: stack,
      );
      final conflict = AppFailure.fromCaught(error).code == '50092';
      try {
        final query = QueryBuilder()
          ..equals('CodEmpresa', params.codEmpresa)
          ..equals('CodSepararEstoque', params.codSepararEstoque)
          ..equals('CodCarrinhoPercurso', params.codCarrinhoPercurso)
          ..equals('ItemCarrinhoPercurso', params.itemCarrinhoPercurso)
          ..equals('CodProduto', params.codProduto);
        if (inserted != null) query.equals('Item', inserted.item);
        final (current, rows) = await (
          _findSeparateItem(params, operationId: operationId),
          _separationItemRepository.select(query..allRows()),
        ).wait;
        // A sessão pode ter várias leituras iguais. Só o item devolvido no INSERT identifica esta leitura.
        if (!conflict &&
            inserted != null &&
            rows.length == 1 &&
            rows.single.item == inserted.item &&
            _matchesScan(rows.single, scan) &&
            current != null &&
            _matchesLine(current, target)) {
          return success(
            AddItemSeparationSuccess.create(
              createdSeparationItem: rows.single,
              updatedSeparateItem: current,
              addedQuantity: params.quantidade,
            ),
          );
        }
      } catch (readError, readStack) {
        AppLogger.warning(
          'Falha ao conferir a leitura',
          tag: 'AddItemSeparationUseCase',
          error: readError,
          stackTrace: readStack,
        );
      }
      return failure(
        AddItemSeparationFailure(
          type: inserted == null
              ? AddItemSeparationFailureType.insertSeparationItemFailed
              : AddItemSeparationFailureType.updateSeparateItemFailed,
          code: conflict ? '50092' : 'SCAN_UNCONFIRMED',
          exception: error,
          message: conflict
              ? 'O estágio do carrinho foi alterado ou encerrado. Reabra a separação antes de continuar.'
              : 'Leitura do produto ${params.codProduto} sem confirmação. Reabra o carrinho e confira os itens e a quantidade antes de repetir a leitura.',
        ),
      );
    }
  }

  bool _matchesScan(SeparationItemModel row, SeparationItemModel expected) =>
      RegExp(r'^\d{5}$').hasMatch(row.item) &&
      row.item != '00000' &&
      row.codEmpresa == expected.codEmpresa &&
      row.codSepararEstoque == expected.codSepararEstoque &&
      row.codCarrinhoPercurso == expected.codCarrinhoPercurso &&
      row.itemCarrinhoPercurso == expected.itemCarrinhoPercurso &&
      row.codProduto == expected.codProduto &&
      row.codSeparador == expected.codSeparador &&
      row.codUnidadeMedida == expected.codUnidadeMedida &&
      row.sessionId == expected.sessionId &&
      row.situacao == ExpeditionItemSituation.separado &&
      row.quantidade == expected.quantidade;

  bool _matchesLine(SeparateItemModel row, SeparateItemModel target) =>
      row.codEmpresa == target.codEmpresa &&
      row.codSepararEstoque == target.codSepararEstoque &&
      row.item == target.item &&
      row.codProduto == target.codProduto &&
      row.quantidadeSeparacao == target.quantidadeSeparacao;

  /// Busca o item de separação correspondente aos parâmetros
  Future<SeparateItemModel?> _findSeparateItem(AddItemSeparationParams params, {required String operationId}) async {
    Future<SeparateItemModel?> lookup() async {
      final separateItems = await _separateItemRepository.select(
        QueryBuilder()
            .equals('CodEmpresa', params.codEmpresa)
            .equals('CodSepararEstoque', params.codSepararEstoque)
            .equals('CodProduto', params.codProduto)
            .equals('Item', params.itemSepararEstoque),
      );

      for (final item in separateItems) {
        if (item.codEmpresa == params.codEmpresa &&
            item.codSepararEstoque == params.codSepararEstoque &&
            item.codProduto == params.codProduto &&
            item.item == params.itemSepararEstoque) {
          return item;
        }
      }

      return null;
    }

    if (_socketOperationRetry != null) {
      return _socketOperationRetry.execute(lookup, operationId: operationId);
    }
    return lookup();
  }

  /// Cria um novo item de separação
  SeparationItemModel _createSeparationItem(AddItemSeparationParams params, int codEmpresa) {
    final now = DateTime.now();

    return SeparationItemModel(
      codEmpresa: codEmpresa,
      codSepararEstoque: params.codSepararEstoque,
      item: '00000',
      sessionId: params.sessionId, //sessionId é o ID/sessionId do socket atual
      situacao: ExpeditionItemSituation.separado,
      codCarrinhoPercurso: params.codCarrinhoPercurso,
      itemCarrinhoPercurso: params.itemCarrinhoPercurso,
      codSeparador: params.codSeparador,
      nomeSeparador: params.nomeSeparador,
      dataSeparacao: now,
      horaSeparacao: AppHelper.formatTime(now),
      codProduto: params.codProduto,
      codUnidadeMedida: params.codUnidadeMedida,
      quantidade: params.quantidade,
    );
  }
}
