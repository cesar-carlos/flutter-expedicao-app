import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_params.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';

class SeparatedProductsViewModel extends ChangeNotifier {
  static const String _cartUpdateListenerId = 'separated_products_viewmodel_cart_update';
  static const String _cartInSeparationCode = 'EM SEPARACAO';
  static const String _cartSeparatingCode = 'SEPARANDO';

  static const String _errorCartNotInSeparation = 'Só é possível excluir itens quando o carrinho está em separação';
  static const String _errorDeleteItem = 'Erro ao excluir item';
  final BasicConsultationRepository<SeparationItemConsultationModel> _repository;
  final DeleteItemSeparationUseCase _deleteItemSeparationUseCase;
  final SeparateCartInternshipEventRepository _cartEventRepository;

  ExpeditionCartRouteInternshipConsultationModel? _cartRouteInternshipConsultation;
  ExpeditionCartRouteInternshipConsultationModel? get cartRouteInternshipConsultation =>
      _cartRouteInternshipConsultation;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _hasError = false;
  bool get hasError => _hasError;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  List<SeparationItemConsultationModel> _items = [];
  List<SeparationItemConsultationModel> get items => List.unmodifiable(_items);
  bool get hasItems => _items.isNotEmpty;

  bool _isPhysical(SeparationItemConsultationModel item) =>
      _cartRouteInternshipConsultation?.situacao != ExpeditionSituation.cancelada &&
      (item.situacao == ExpeditionItemSituation.separado || item.situacao == ExpeditionItemSituation.finalizado);

  int get totalItems => _items.where(_isPhysical).length;
  String get totalQuantity => _total(_items.where(_isPhysical));

  String _total(Iterable<SeparationItemConsultationModel> rows) => StockShortageQuantity.formatScaled(
    rows.fold<BigInt>(BigInt.zero, (sum, item) => sum + item.exactQuantity.scaledValue),
  );

  bool get isCartInSeparationStatus =>
      _cartRouteInternshipConsultation?.situacao.code == _cartInSeparationCode ||
      _cartRouteInternshipConsultation?.situacao.code == _cartSeparatingCode;

  bool get hasCartStatusChanged => _cartStatusChanged;

  bool _disposed = false;

  bool _isReadOnly = false;
  bool get isReadOnly => _isReadOnly;

  bool _isCancelling = false;
  bool get isCancelling => _isCancelling;

  String? _cancellingItemId;
  String? get cancellingItemId => _cancellingItemId;

  bool _cartEventListenersRegistered = false;
  bool _cartStatusChanged = false;
  bool _silentResyncInFlight = false;
  bool _silentResyncQueued = false;

  final CancelCartUseCase? _cancel;
  final CartEditGuard? _editGuard;
  final ISocketConnectionPort? _socket;
  final ActiveSeparations? _documents;
  late final int? _identity;
  bool get _documentBlocked {
    final cart = _cartRouteInternshipConsultation;
    return _identity != _documents?.identity ||
        (cart != null && cart.origem.code == 'SE' && _documents?.blocked(cart.codEmpresa, cart.codOrigem) == true);
  }

  bool _verified = false;
  int _revision = 0;
  void _connectionChanged() {
    _revision++;
    _verified = false;
    _safeNotifyListeners();
    if (_socket?.isConnected == true && _socket?.isTrafficPaused == false) unawaited(resyncVisibleDataSilently());
  }

  Future<void> _refresh(ExpeditionCartRouteInternshipConsultationModel cart) async {
    final revision = _revision;
    _verified = false;
    final stage = _isReadOnly ? cart : await _editGuard?.refresh(cart) ?? cart;
    final items = await _loadItemsForCart(stage);
    if (_disposed || revision != _revision) return;
    if (stage.situacao != cart.situacao) _cartStatusChanged = true;
    _cartRouteInternshipConsultation = stage;
    _items = items;
    _verified = true;
  }

  SeparatedProductsViewModel.withDependencies(
    this._repository,
    this._deleteItemSeparationUseCase,
    this._cartEventRepository, [
    this._cancel,
    this._editGuard,
    this._socket,
    this._documents,
  ]) {
    _identity = _documents?.identity;
    _documents?.observe(this, _safeNotifyListeners);
    _socket?.addListener(_connectionChanged);
  }

  @override
  void dispose() {
    _disposed = true;
    _documents?.remove(this);
    _socket?.removeListener(_connectionChanged);
    stopCartEventMonitoring();
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> loadSeparatedProducts(
    ExpeditionCartRouteInternshipConsultationModel cart, {
    bool isReadOnly = false,
  }) async {
    if (_disposed) return;

    try {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
      _cartRouteInternshipConsultation = cart;
      if (cart.origem.code == 'SE' && _identity == _documents?.identity) {
        _documents?.edit(this, cart.codEmpresa, cart.codOrigem);
      }
      _isReadOnly = isReadOnly;
      _cartStatusChanged = false;
      _safeNotifyListeners();

      startCartEventMonitoring();
      await _refresh(cart);
    } catch (e, s) {
      // Bug QQQQ: antes era `if (kDebugMode) {}` (bloco vazio).
      // Erro era silencioso, dificultando diagnostico em release.
      AppLogger.error('Erro ao carregar produtos separados', tag: 'SeparatedProductsVM', error: e, stackTrace: s);
      _hasError = true;
      _errorMessage = AppFailure.forUser(e, fallback: 'Erro ao carregar produtos separados.');
    } finally {
      _isLoading = false;
      _safeNotifyListeners();
      if (_silentResyncQueued && !_silentResyncInFlight) {
        _silentResyncQueued = false;
        unawaited(resyncVisibleDataSilently());
      }
    }
  }

  Future<void> refresh() async {
    if (_disposed || _cartRouteInternshipConsultation == null) return;
    await loadSeparatedProducts(_cartRouteInternshipConsultation!, isReadOnly: _isReadOnly);
  }

  Future<void> resyncVisibleDataSilently() async {
    if (_disposed || _cartRouteInternshipConsultation == null) return;

    if (_silentResyncInFlight) {
      _silentResyncQueued = true;
      return;
    }

    if (_isLoading) {
      _silentResyncQueued = true;
      return;
    }

    _silentResyncInFlight = true;
    try {
      final cart = _cartRouteInternshipConsultation!;
      await _refresh(cart);
      if (_disposed) return;

      _hasError = false;
      _safeNotifyListeners();
    } catch (e, s) {
      if (_disposed) return;
      _setError(AppFailure.forUser(e, fallback: 'Recarregue o carrinho.'));
      AppLogger.debug(
        'Falha no resync silencioso dos produtos separados',
        tag: 'SeparatedProductsVM',
        error: e,
        stackTrace: s,
      );
    } finally {
      if (!_disposed) {
        _silentResyncInFlight = false;
        if (_silentResyncQueued) {
          _silentResyncQueued = false;
          unawaited(resyncVisibleDataSilently());
        }
      }
    }
  }

  Future<void> retry() async {
    if (_disposed || _cartRouteInternshipConsultation == null) return;

    _hasError = false;
    _errorMessage = null;
    await loadSeparatedProducts(_cartRouteInternshipConsultation!, isReadOnly: _isReadOnly);
  }

  List<SeparationItemConsultationModel> getItemsBySeparador(int codSeparador) {
    return _items.where((item) => item.codSeparador == codSeparador).toList();
  }

  Map<String, List<SeparationItemConsultationModel>> groupBySeparador() {
    final Map<String, List<SeparationItemConsultationModel>> grouped = {};

    for (final item in _items) {
      final key = '${item.codSeparador} - ${item.nomeSeparador}';
      if (!grouped.containsKey(key)) {
        grouped[key] = [];
      }
      grouped[key]!.add(item);
    }

    return grouped;
  }

  Map<String, Map<String, dynamic>> getStatsBySeparador() {
    final grouped = groupBySeparador();
    final Map<String, Map<String, dynamic>> stats = {};

    grouped.forEach((key, items) {
      final physical = items.where(_isPhysical);
      stats[key] = {'totalItems': physical.length, 'totalQuantity': _total(physical), 'items': items};
    });

    return stats;
  }

  bool isItemBeingCancelled(String itemId) => _isCancelling && _cancellingItemId == itemId;

  bool get canCancelItems =>
      !_documentBlocked &&
      (_editGuard == null || _verified) &&
      !_isReadOnly &&
      _cartRouteInternshipConsultation?.situacao == ExpeditionSituation.separando;

  Future<bool> deleteItem(
    SeparationItemConsultationModel item, {
    Future<bool> Function(VerifiedShortage)? confirmMark,
  }) async {
    if (!_canPerformDeleteOperation()) return false;

    try {
      _errorMessage = null;
      _setDeletingState(item.item);

      if (item.situacao == ExpeditionItemSituation.quebraEstoque) {
        final cancel = _cancel;
        final cart = _cartRouteInternshipConsultation;
        if (cancel == null || cart == null || confirmMark == null) {
          _setError('Confirmação de falta indisponível.');
          return false;
        }
        String? warning;
        try {
          final request = (await cancel.prepare(cart, selected: item)).getOrThrow();
          if (_disposed || !await confirmMark(request.marks.single)) return false;
          if (_disposed || !canCancelItems || _cartRouteInternshipConsultation != cart) {
            throw DataFailure(message: 'Carrinho alterado. Confira novamente.');
          }
          (await cancel(request)).getOrThrow();
        } catch (error) {
          warning = '${AppFailure.forUser(error)} Confira a falta antes de confirmar novamente.';
        }
        try {
          final revision = _revision;
          final (stage, rows) = await (cancel.readStage(cart), _loadItemsForCart(cart)).wait;
          if (_disposed || revision != _revision || _documentBlocked) return false;
          _cartStatusChanged = stage.situacao != cart.situacao;
          _cartRouteInternshipConsultation = stage;
          _items = rows;
          _hasError = false;
        } catch (error) {
          _verified = false;
          warning = '${warning ?? "Exclusão confirmada."} Falha ao atualizar: ${AppFailure.forUser(error)}';
          _hasError = true;
        }
        _errorMessage = warning;
        return warning == null;
      }
      final stage = _cartRouteInternshipConsultation!;
      if (!_items.any((row) => identical(row, item)) ||
          item.codEmpresa != stage.codEmpresa ||
          item.codSepararEstoque != stage.codOrigem ||
          item.codCarrinho != stage.codCarrinho ||
          item.codCarrinhoPercurso != stage.codCarrinhoPercurso ||
          item.itemCarrinhoPercurso != stage.item) {
        _setError('A lista mudou. Confira a leitura atual antes de excluir.');
        return false;
      }
      final params = DeleteItemSeparationParams(item);
      final result = await _deleteItemSeparationUseCase.call(params);
      if (_disposed || _documentBlocked) return false;

      return await result.fold(
        (success) async {
          await refresh();
          return true;
        },
        (failure) async {
          await resyncVisibleDataSilently();
          _setError(AppFailure.forUser(failure, fallback: _errorDeleteItem));
          return false;
        },
      );
    } catch (e) {
      await resyncVisibleDataSilently();
      _setError(AppFailure.forUser(e, fallback: _errorDeleteItem));
      return false;
    } finally {
      _clearDeletingState();
    }
  }

  bool _canPerformDeleteOperation() {
    if (_disposed || _cartRouteInternshipConsultation == null) return false;
    if (_isCancelling) return false;
    if (!canCancelItems) {
      _errorMessage = _errorCartNotInSeparation;
      return false;
    }
    return true;
  }

  void _setDeletingState(String itemId) {
    _isCancelling = true;
    _cancellingItemId = itemId;
    _safeNotifyListeners();
  }

  void _clearDeletingState() {
    _isCancelling = false;
    _cancellingItemId = null;
    _safeNotifyListeners();
  }

  void _setError(String message) {
    // Bug PPPP: antes _setError nao chamava notifyListeners. Funcionava
    // por sorte quando o caller (deleteItem) tinha _clearDeletingState
    // no finally — mas era fragil. Agora notifica explicitamente.
    _hasError = true;
    _errorMessage = message;
    _safeNotifyListeners();
  }

  void startCartEventMonitoring() {
    if (_disposed || _cartRouteInternshipConsultation == null) return;
    _registerCartEventListener();
  }

  void stopCartEventMonitoring() {
    if (_disposed) return;
    _unregisterCartEventListener();
  }

  void _registerCartEventListener() {
    if (_disposed || _cartEventListenersRegistered || _cartRouteInternshipConsultation == null) return;

    try {
      // Ver [EventServiceImpl]: com allEvent=false, eventos com Session == socket atual sao ignorados.
      _cartEventRepository.addListener(
        EventListenerModel(
          id: _cartUpdateListenerId,
          event: Event.update,
          callback: _onCartEvent,
          refreshBalance: _refreshBalance,
          allEvent: true,
        ),
      );

      _cartEventListenersRegistered = true;
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao registrar evento de carrinho', tag: 'SeparatedProductsVM', error: e);
      }
    }
  }

  void _unregisterCartEventListener() {
    if (!_cartEventListenersRegistered) return;

    try {
      _cartEventRepository.removeListener(_cartUpdateListenerId);
      _cartEventListenersRegistered = false;
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao desregistrar evento de carrinho', tag: 'SeparatedProductsVM', error: e);
      }
    }
  }

  Future<void> _refreshBalance(int company, int document) async {
    final cart = _cartRouteInternshipConsultation;
    if (_disposed ||
        cart == null ||
        cart.origem.code != 'SE' ||
        cart.codEmpresa != company ||
        cart.codOrigem != document) {
      return;
    }
    final revision = ++_revision;
    _verified = false;
    _safeNotifyListeners();
    await resyncVisibleDataSilently();
    if (!_disposed && (!_verified || revision != _revision || _hasError)) {
      throw StateError('Releitura dos produtos pendente.');
    }
  }

  void _onCartEvent(BasicEventModel event) {
    if (_disposed || _cartRouteInternshipConsultation == null) return;

    try {
      _processCartEventData(event);
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao processar evento de carrinho', tag: 'SeparatedProductsVM', error: e);
      }
    }
  }

  void _processCartEventData(BasicEventModel event) {
    if (event.data == null || _cartRouteInternshipConsultation == null) return;

    try {
      if (event.data is Map<String, dynamic>) {
        final dataMap = event.data as Map<String, dynamic>;
        if (_eventAffectsCurrentCart(dataMap)) {
          unawaited(resyncVisibleDataSilently());
        }
      }
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao processar evento de carrinho', tag: 'SeparatedProductsVM', error: e);
      }
    }
  }

  bool _eventAffectsCurrentCart(Map<String, dynamic> dataMap) {
    final bulk = dataMap['BulkSeparation'];
    final current = _cartRouteInternshipConsultation;
    if (bulk is Map && current != null) {
      if (current.origem.code != 'SE' ||
          bulk['CodEmpresa'] != current.codEmpresa ||
          bulk['CodSepararEstoque'] != current.codOrigem ||
          (bulk['Falta'] != true &&
              (bulk['CodCarrinho'] != current.codCarrinho ||
                  bulk['CodCarrinhoPercurso'] != current.codCarrinhoPercurso ||
                  bulk['ItemCarrinhoPercurso'] != current.item))) {
        return false;
      }
      _revision++;
      _verified = false;
      _safeNotifyListeners();
      return true;
    }
    final mutations = dataMap['Mutation'];
    if (mutations is List) {
      var affectedCurrentCart = false;
      for (final mutation in mutations) {
        if (mutation is! Map<String, dynamic>) continue;
        final cartData = ExpeditionCartRouteInternshipConsultationModel.fromJson(mutation);
        affectedCurrentCart = _handleCurrentCartMutation(cartData) || affectedCurrentCart;
      }
      return affectedCurrentCart;
    }

    final cartData = ExpeditionCartRouteInternshipConsultationModel.fromJson(dataMap);
    return _handleCurrentCartMutation(cartData);
  }

  bool _handleCurrentCartMutation(ExpeditionCartRouteInternshipConsultationModel cartData) {
    if (!_isSameCart(cartData)) return false;

    final oldSituation = _cartRouteInternshipConsultation!.situacao.code;
    final newSituation = cartData.situacao.code;

    if (oldSituation != newSituation) {
      _cartStatusChanged = true;
    }

    _verified = false;
    _revision++;
    _cartRouteInternshipConsultation = cartData;

    if (oldSituation != newSituation) {
      _safeNotifyListeners();
    }

    return true;
  }

  bool _isSameCart(ExpeditionCartRouteInternshipConsultationModel cartData) {
    return cartData.codEmpresa == _cartRouteInternshipConsultation!.codEmpresa &&
        cartData.codCarrinhoPercurso == _cartRouteInternshipConsultation!.codCarrinhoPercurso &&
        cartData.item == _cartRouteInternshipConsultation!.item;
  }

  Future<List<SeparationItemConsultationModel>> _loadItemsForCart(
    ExpeditionCartRouteInternshipConsultationModel cart,
  ) async {
    final items = await _repository.selectConsultation(_buildSeparatedProductsQuery(cart));

    items.sort((a, b) {
      final dateComparison = b.dataSeparacao.compareTo(a.dataSeparacao);
      if (dateComparison != 0) return dateComparison;

      return b.horaSeparacao.compareTo(a.horaSeparacao);
    });

    return items;
  }

  QueryBuilder _buildSeparatedProductsQuery(ExpeditionCartRouteInternshipConsultationModel cart) {
    return QueryBuilder()
      ..equals('CodEmpresa', cart.codEmpresa.toString())
      ..equals('CodSepararEstoque', cart.codOrigem.toString())
      ..equals('CodCarrinhoPercurso', cart.codCarrinhoPercurso.toString())
      ..equals('ItemCarrinhoPercurso', cart.item)
      ..allRows(thenBy: ['CodProduto']);
  }
}
