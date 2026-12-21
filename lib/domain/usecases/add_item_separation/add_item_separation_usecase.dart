import 'package:data7_expedicao/domain/services/separation_line_edits.dart';
import 'package:data7_expedicao/domain/repositories/i_reviewed_scan_repository.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';

import 'package:uuid/uuid.dart';

import 'package:data7_expedicao/core/metrics/metrics_collector.dart';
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
/// - Reler a quantidade de separação calculada pelo servidor
class AddItemSeparationUseCase {
  final EditPermission? beginEdit;
  final int Function()? generation;
  final GuardCartItems? guardItems;
  final StockShortagePendingGuard? shortageGuard;
  final BasicRepository<SeparateItemModel> _separateItemRepository;
  final BasicRepository<SeparationItemModel> _separationItemRepository;
  final IUserSessionService _userSessionService;
  final MetricsCollector? _metricsCollector;
  static const _uuid = Uuid();

  final SeparationLineEdits lineEdits;
  AddItemSeparationUseCase({
    SeparationLineEdits? lineEdits,
    this.beginEdit,
    this.generation,
    this.guardItems,
    this.shortageGuard,
    required BasicRepository<SeparateItemModel> separateItemRepository,
    required BasicRepository<SeparationItemModel> separationItemRepository,
    required IUserSessionService userSessionService,
    MetricsCollector? metricsCollector,
  }) : lineEdits = lineEdits ?? SeparationLineEdits(),
       _separateItemRepository = separateItemRepository,
       _separationItemRepository = separationItemRepository,
       _userSessionService = userSessionService,
       _metricsCollector = metricsCollector;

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

    void Function()? release;
    try {
      // 1. Validar parâmetros
      if (!params.isValid) {
        final errors = params.validationErrors;
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.invalidParams('Parâmetros inválidos: ${errors.join(', ')}'));
      }

      release = lineEdits.acquire(
        params.codEmpresa,
        params.codSepararEstoque,
        params.itemSepararEstoque,
        shortage: false,
      );
      // 2. Verificar usuário autenticado (usar fornecido ou carregar)
      final allowed = beginEdit?.call(params.codEmpresa, params.codSepararEstoque);
      final initial = generation?.call();
      UserSystemModel user = userSystem ?? await _loadUserSystem();

      // 3. Buscar item de separação disponível
      final separateItem = await _findSeparateItem(params);
      if (separateItem == null) {
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.separateItemNotFound(params.codProduto));
      }

      // 4. Validar quantidade disponível
      final availableQuantity = separateItem.available;
      if (availableQuantity.compareTo(StockShortageQuantity.parse(params.quantidade.toString())) < 0) {
        _recordOperationEnd(operationId, started, false);
        return failure(
          AddItemSeparationFailure.insufficientQuantity(
            requested: params.quantidade,
            available: availableQuantity.numeric.toDouble(),
            codProduto: params.codProduto,
          ),
        );
      }

      // 5. Uma única inserção. O servidor recalcula o saldo na mesma transação.
      if (user.codEmpresa != null && user.codEmpresa != params.codEmpresa) {
        _recordOperationEnd(operationId, started, false);
        return failure(AddItemSeparationFailure.invalidParams('Empresa da sessão divergente.'));
      }
      if (user.codUsuario != params.codSeparador || allowed?.call() == false || initial != generation?.call()) {
        throw AuthFailure.unauthenticated();
      }
      final result = await editCartItems(
        guardItems,
        params.codEmpresa,
        params.codSepararEstoque,
        () => _writeScan(params, initial, allowed),
      );
      final success = result.isSuccess();
      _recordOperationEnd(operationId, started, success);
      return result;
    } on AppFailure catch (e) {
      _recordOperationEnd(operationId, started, false);
      return failure(e);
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
    } finally {
      release?.call();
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
    int? initial,
    bool Function()? allowed,
  ) async {
    await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque, item: params.itemSepararEstoque);
    final operator = (await _userSessionService.loadUserSession())?.userSystemModel;
    if (operator?.codUsuario != params.codSeparador || allowed?.call() == false || initial != generation?.call()) {
      throw AuthFailure.unauthenticated();
    }
    final scan = _createSeparationItem(params, params.codEmpresa);
    SeparationItemModel? inserted;
    try {
      final repository = _separationItemRepository;
      final checked = repository is IReviewedScanRepository
          ? await (repository as IReviewedScanRepository).insertReviewed(scan, params.itemSepararEstoque)
          : null;
      final receipt = checked == null ? await repository.insert(scan) : [checked.scan];
      if (receipt.length != 1 || !_matchesScan(receipt.single, scan)) {
        throw DataFailure(message: 'Recibo da leitura inválido.');
      }
      inserted = receipt.single;
      final current = checked?.balance ?? await _findSeparateItem(params);
      if (current == null) {
        throw DataFailure(message: 'Saldo da leitura sem confirmação.');
      }
      return success(
        AddItemSeparationSuccess.create(
          createdSeparationItem: inserted,
          updatedSeparateItem: current,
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
        // Sem recibo, nem mesmo uma leitura idêntica prova qual operação foi gravada.
        await Future.wait<Object?>([
          if (inserted == null) _findSeparateItem(params),
          _separationItemRepository.select(query..allRows()),
        ]);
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
              : AddItemSeparationFailureType.balanceReadFailed,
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
      row.exactQuantity == expected.exactQuantity;

  Future<SeparateItemModel?> _findSeparateItem(AddItemSeparationParams params) async {
    final rows = await _separateItemRepository.select(
      QueryBuilder()
        ..equals('CodEmpresa', params.codEmpresa)
        ..equals('CodSepararEstoque', params.codSepararEstoque)
        ..equals('CodProduto', params.codProduto)
        ..equals('Item', params.itemSepararEstoque),
    );
    final matches = rows.where(
      (item) =>
          item.codEmpresa == params.codEmpresa &&
          item.codSepararEstoque == params.codSepararEstoque &&
          item.codProduto == params.codProduto &&
          item.codUnidadeMedida == params.codUnidadeMedida &&
          item.item == params.itemSepararEstoque,
    );
    if (matches.length != 1) return null;
    final current = matches.single;
    if (!current.quantidadeSeparacao.isFinite || current.quantidadeSeparacao < 0) return null;
    return current;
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
