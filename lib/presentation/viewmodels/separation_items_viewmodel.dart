import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/cart_reconciliation_failure.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_cancellation_review.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/utils/picking_utils.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/filter/carts_filters_model.dart';
import 'package:data7_expedicao/domain/models/filter/separate_items_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_status.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/domain/services/separate_item_unit_conversions_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/separation_carts_filters_controller.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/separation_items_filters_controller.dart';

enum SeparateItemsState { initial, loading, loaded, error }

class SeparationItemsViewModel extends ChangeNotifier {
  late final BasicConsultationRepository<SeparateItemConsultationModel> _repository;
  late final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> _cartRepository;
  late final BasicRepository<ExpeditionSectorStockModel> _sectorStockRepository;
  late final IFiltersStorageService _filtersStorage;
  late final SeparateCartInternshipEventRepository _cartEventRepository;
  late final SeparateItemUnitConversionsService _unitConversions;
  late final SeparationItemsFiltersController _itemsFiltersController;
  late final SeparationCartsFiltersController _cartsFiltersController;

  SeparationItemsViewModel() {
    try {
      _repository = locator<BasicConsultationRepository<SeparateItemConsultationModel>>();
      _cartRepository = locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>();
      _sectorStockRepository = locator<BasicRepository<ExpeditionSectorStockModel>>();
      _filtersStorage = locator<IFiltersStorageService>();
      _cartEventRepository = locator<SeparateCartInternshipEventRepository>();
      _unitConversions = locator<SeparateItemUnitConversionsService>();
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao inicializar SeparationItemsViewModel', tag: 'SeparationItemsVM', error: e);
      }
      rethrow;
    }
    _initControllers();
  }

  SeparationItemsViewModel.withDependencies(
    BasicConsultationRepository<SeparateItemConsultationModel> repository,
    BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> cartRepository,
    BasicRepository<ExpeditionSectorStockModel> sectorStockRepository,
    IFiltersStorageService filtersStorage,
    SeparateCartInternshipEventRepository cartEventRepository,
    SeparateItemUnitConversionsService unitConversions,
  ) {
    _repository = repository;
    _cartRepository = cartRepository;
    _sectorStockRepository = sectorStockRepository;
    _filtersStorage = filtersStorage;
    _cartEventRepository = cartEventRepository;
    _unitConversions = unitConversions;
    _initControllers();
  }

  ActiveSeparations? _active;
  late final int? _identity;

  bool get documentBlocked {
    final row = _separation;
    return _identity != _active?.identity ||
        row != null &&
            (row.situacao.code == 'CANCELADA' || _active?.blocked(row.codEmpresa, row.codSepararEstoque) == true);
  }

  void _setDocument(SeparateConsultationModel row) {
    if (_identity != _active?.identity) return;
    _active?.edit(this, row.codEmpresa, row.codSepararEstoque);
    _active?.accept(row);
    _separation = _active?.current(row) ?? row;
  }

  void _documentChanged() {
    final row = _separation;
    if (_disposed || row == null) return;
    final current = _active!.current(row);
    if (!identical(current, row)) {
      _separation = current;
      unawaited(resyncVisibleDataSilently());
    }
    _safeNotifyListeners();
  }

  void _initControllers() {
    if (locator.isRegistered<ActiveSeparations>()) {
      _active = locator<ActiveSeparations>()
        ..watch(this, () => [?_separation])
        ..observe(this, _documentChanged);
    }
    _identity = _active?.identity;
    _itemsFiltersController = SeparationItemsFiltersController(storage: _filtersStorage);
    _cartsFiltersController = SeparationCartsFiltersController(storage: _filtersStorage);
  }

  SeparateItemsState _state = SeparateItemsState.initial;
  String? _errorMessage;
  bool _disposed = false;

  SeparateConsultationModel? _separation;
  List<SeparateItemConsultationModel> _items = [];

  List<ExpeditionCartRouteInternshipConsultationModel> _carts = [];
  bool _cartsLoaded = false;

  List<ExpeditionSectorStockModel> _availableSectors = [];
  List<ExpeditionSectorStockModel>? _availableSectorsUnmodifiable;
  bool _sectorsLoaded = false;

  bool _isCancelling = false;
  int? _cancellingCartId;
  String? _lastCancelError;

  static const String _cartInsertListenerId = 'separation_items_viewmodel_cart_insert';
  static const String _cartUpdateListenerId = 'separation_items_viewmodel_cart_update';
  static const String _cartDeleteListenerId = 'separation_items_viewmodel_cart_delete';
  bool _cartEventListenersRegistered = false;
  bool _isRefreshing = false;
  bool _loadingCarts = false;

  void _flushQueuedResync() {
    if (_disposed || !_silentResyncQueued || _silentResyncInFlight || _isRefreshing || isLoading || _loadingCarts) {
      return;
    }
    _silentResyncQueued = false;
    unawaited(resyncVisibleDataSilently());
  }

  int _itemRevision = 0;
  int _cartRevision = 0;
  bool _silentResyncInFlight = false;
  bool _silentResyncQueued = false;

  SeparateItemsState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoadingCarts => _loadingCarts;
  bool get isLoading => _state == SeparateItemsState.loading;
  bool get hasError => _state == SeparateItemsState.error;
  bool get hasData => _items.isNotEmpty;

  SeparateConsultationModel? get separation => _separation;
  List<SeparateItemConsultationModel> get items => List.unmodifiable(_items);
  List<ExpeditionCartRouteInternshipConsultationModel> get carts => List.unmodifiable(_carts);

  int get totalItems => _items.length;
  int get totalCarts => _carts.length;
  bool get hasCartsData => _carts.isNotEmpty;
  bool get cartsLoaded => _cartsLoaded;

  bool get isCancelling => _isCancelling;
  bool isCartBeingCancelled(int cartId) => _isCancelling && _cancellingCartId == cartId;
  String? get lastCancelError => _lastCancelError;
  int get itemsSeparados => _items.where((item) => item.isCompletamenteSeparado).length;
  int get itemsPendentes => totalItems - itemsSeparados;
  double get percentualConcluido => totalItems > 0 ? (itemsSeparados / totalItems) * 100 : 0;
  int get displayedProgress => isSeparationComplete ? 100 : percentualConcluido.round().clamp(0, 99);

  SeparateItemsFiltersModel get itemsFilters => _itemsFiltersController.current;
  CartsFiltersModel get cartsFilters => _cartsFiltersController.current;
  bool get hasActiveItemsFilters => _itemsFiltersController.hasActive;
  bool get hasActiveCartsFilters => _cartsFiltersController.hasActive;

  List<SeparationItemStatus> get situacaoFilterOptions => SeparationItemStatus.availableForFilter;

  List<ExpeditionSectorStockModel> get availableSectors {
    _availableSectorsUnmodifiable ??= List.unmodifiable(_availableSectors);
    return _availableSectorsUnmodifiable!;
  }

  bool get sectorsLoaded => _sectorsLoaded;

  ExpeditionCartRouteInternshipConsultationModel? getCartSnapshot({
    required int codEmpresa,
    required int codCarrinhoPercurso,
    required String item,
  }) {
    for (final cart in _carts) {
      if (cart.codEmpresa == codEmpresa && cart.codCarrinhoPercurso == codCarrinhoPercurso && cart.item == item) {
        return cart;
      }
    }
    return null;
  }

  Future<void> loadSeparationItems(SeparateConsultationModel separation) async {
    if (_disposed) return;

    final revision = ++_itemRevision;
    try {
      _setState(SeparateItemsState.loading);
      _clearError();

      _setDocument(separation);

      final queryBuilder = QueryBuilder()
        ..equals('CodEmpresa', separation.codEmpresa.toString())
        ..equals('CodSepararEstoque', separation.codSepararEstoque.toString())
        ..allRows(thenBy: ['CodProduto']);

      await _itemsFiltersController.loadSavedAndApplyToQuery(queryBuilder);

      final items = await _attachUnitConversions(
        _repository.selectConsultation(queryBuilder),
        codEmpresa: separation.codEmpresa,
        codSepararEstoque: separation.codSepararEstoque,
      );

      if (_disposed) return;

      if (revision != _itemRevision) return;
      if (_silentResyncQueued) {
        _state = SeparateItemsState.loaded;
        return;
      }
      items.sort(_compareItemsByAddress);

      _items = _itemsFiltersController.applySituacaoLocal(items);
      _setState(SeparateItemsState.loaded);
    } catch (e) {
      if (_disposed) return;
      if (revision != _itemRevision) return;
      _setError('Erro ao carregar itens da separação: ${_getErrorMessage(e)}');
    } finally {
      _flushQueuedResync();
    }
  }

  Future<void> loadSeparationCarts(SeparateConsultationModel separation) async {
    if (_disposed) return;

    final revision = ++_cartRevision;
    _loadingCarts = true;
    _safeNotifyListeners();
    try {
      final queryBuilder = QueryBuilder()
        ..equals('CodEmpresa', separation.codEmpresa)
        ..equals('CodOrigem', separation.codSepararEstoque.toString())
        ..equals('Origem', ExpeditionOrigem.separacaoEstoque.code)
        ..orderByDesc('Item')
        ..allRows(thenBy: ['CodCarrinhoPercurso']);

      await _cartsFiltersController.loadSavedAndApplyToQuery(queryBuilder);

      final carts = await _cartRepository.selectConsultation(queryBuilder);

      if (_disposed) return;

      if (revision != _cartRevision || _silentResyncQueued) return;
      final filteredCarts = _cartsFiltersController.applySituacaoLocal(carts);

      _carts = filteredCarts..sort((a, b) => b.item.compareTo(a.item));
      _cartsLoaded = true;
    } catch (e, s) {
      if (_disposed) return;
      if (revision != _cartRevision) return;
      // Bug RRRR: antes era catch silencioso (sem log) que ainda
      // setava _cartsLoaded=true. Usuario via lista vazia sem
      // pista do motivo. Agora logamos e mantemos comportamento.
      AppLogger.warning('Erro ao carregar carrinhos da separacao', tag: 'SeparationItemsVM', error: e, stackTrace: s);
      _cartsLoaded = true;
    } finally {
      if (revision == _cartRevision) {
        _loadingCarts = false;
        _safeNotifyListeners();
      }
      _flushQueuedResync();
    }
  }

  Future<void> refresh() async {
    if (_isRefreshing || _disposed) return;
    _isRefreshing = true;
    try {
      if (_separation != null) {
        final sep = _separation!;
        await Future.wait([loadSeparationItems(sep), loadSeparationCarts(sep)]);
      }

      if (!_sectorsLoaded) {
        await loadAvailableSectors();
      }
    } finally {
      _isRefreshing = false;
      _flushQueuedResync();
    }
  }

  Future<void> refreshWithSeparation(SeparateConsultationModel? fresh) async {
    if (_isRefreshing || _disposed) return;
    _isRefreshing = true;
    try {
      if (fresh != null) _setDocument(fresh);

      if (_separation != null) {
        final sep = _separation!;
        await Future.wait([loadSeparationItems(sep), loadSeparationCarts(sep)]);
      }

      if (!_sectorsLoaded) {
        await loadAvailableSectors();
      }
    } finally {
      _isRefreshing = false;
      _flushQueuedResync();
    }
  }

  Future<void> resyncVisibleDataSilently({void Function()? onApplied}) async {
    if (_disposed || _separation == null) return;

    if (_silentResyncInFlight) {
      _silentResyncQueued = true;
      return;
    }

    if (_isRefreshing || isLoading || _loadingCarts) {
      _silentResyncQueued = true;
      return;
    }

    _silentResyncInFlight = true;
    final items = ++_itemRevision;
    final carts = ++_cartRevision;
    bool valid() => !_disposed && !_silentResyncQueued && items == _itemRevision && carts == _cartRevision;
    try {
      final result = await (_readItems(), _readCarts()).wait;
      if (!valid()) return;
      _items = result.$1;
      _carts = result.$2;
      onApplied?.call();

      _cartsLoaded = true;
      _clearError();
      _state = SeparateItemsState.loaded;
      _safeNotifyListeners();
    } catch (e, s) {
      if (!valid()) return;
      _setError('Falha ao atualizar saldos e carrinhos. Recarregue a separação antes de continuar.');
      AppLogger.warning(
        'Falha no resync silencioso dos itens da separacao',
        tag: 'SeparationItemsVM',
        error: e,
        stackTrace: s,
      );
    } finally {
      if (!_disposed) {
        _silentResyncInFlight = false;
        if ((items != _itemRevision) != (carts != _cartRevision)) _silentResyncQueued = true;
        if (_silentResyncQueued) {
          _silentResyncQueued = false;
          unawaited(resyncVisibleDataSilently());
        }
      }
    }
  }

  void updateSeparation(SeparateConsultationModel separation) {
    if (_disposed) return;
    _setDocument(separation);
    _safeNotifyListeners();
  }

  Future<void>? _sectorRequest;

  Future<void> loadAvailableSectors() =>
      _sectorRequest ??= _loadAvailableSectors().whenComplete(() => _sectorRequest = null);

  Future<void> _loadAvailableSectors() async {
    if (_disposed || _sectorsLoaded) return;

    try {
      final queryBuilder = QueryBuilder()
        ..equals('Ativo', Situation.ativo.code)
        ..allRows(orderField: 'Descricao', thenBy: ['CodSetorEstoque']);

      final sectors = await _sectorStockRepository.select(queryBuilder);

      if (_disposed) return;
      _availableSectorsUnmodifiable = null;
      _availableSectors = sectors;
      _sectorsLoaded = true;
      _safeNotifyListeners();
    } catch (e) {
      if (_disposed) return;

      // Log fora do `if (kDebugMode)` para que erros tambem apareçam
      // em release builds (AppLogger ja respeita o nivel global).
      AppLogger.error('Erro ao carregar setores de estoque', tag: 'SeparationItemsVM', error: e);
      _sectorsLoaded = false;
      _safeNotifyListeners();
    }
  }

  SeparateItemConsultationModel? findItem(String searchTerm) {
    final term = searchTerm.trim().toLowerCase();

    return _items.cast<SeparateItemConsultationModel?>().firstWhere((item) {
      if (item == null) return false;
      return item.codProduto.toString() == term ||
          (item.codigoBarras?.toLowerCase().contains(term) ?? false) ||
          item.nomeProduto.toLowerCase().contains(term);
    }, orElse: () => null);
  }

  bool validateProductInSeparation(String searchValue) {
    final trimmedValue = searchValue.trim();

    return _items.any(
      (item) => item.codProduto.toString() == trimmedValue || (item.codigoBarras?.trim() == trimmedValue),
    );
  }

  bool get isSeparationComplete => totalItems > 0 && itemsPendentes == 0;

  Future<void> applyItemsFilters(SeparateItemsFiltersModel filters) async {
    if (_disposed) return;

    try {
      await _itemsFiltersController.apply(filters);
      await _loadFilteredItems();
      _safeNotifyListeners();
    } catch (e) {
      _setError('Erro ao aplicar filtros de produtos: ${_getErrorMessage(e)}');
    }
  }

  Future<void> applyCartsFilters(CartsFiltersModel filters) async {
    if (_disposed) return;

    try {
      await _cartsFiltersController.apply(filters);
      await _loadFilteredCarts();
      _safeNotifyListeners();
    } catch (e) {
      _setError('Erro ao aplicar filtros de carrinhos: ${_getErrorMessage(e)}');
    }
  }

  Future<void> clearItemsFilters() async {
    if (_disposed) return;

    try {
      await _itemsFiltersController.clear();
      await _loadFilteredItems();
      _safeNotifyListeners();
    } catch (e) {
      _setError('Erro ao limpar filtros de produtos: ${_getErrorMessage(e)}');
    }
  }

  Future<void> clearCartsFilters() async {
    if (_disposed) return;

    try {
      await _cartsFiltersController.clear();
      await _loadFilteredCarts();
      _safeNotifyListeners();
    } catch (e) {
      _setError('Erro ao limpar filtros de carrinhos: ${_getErrorMessage(e)}');
    }
  }

  void _setState(SeparateItemsState newState) {
    if (_disposed) return;
    _state = newState;
    _safeNotifyListeners();
  }

  void _setError(String message) {
    if (_disposed) return;
    _errorMessage = message;
    _setState(SeparateItemsState.error);
  }

  void _clearError() {
    if (_disposed) return;
    _errorMessage = null;
  }

  @override
  void dispose() {
    _active?.remove(this);
    stopCartEventMonitoring();
    _disposed = true;
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  String _getErrorMessage(dynamic error) {
    return AppFailure.forUser(error, fallback: 'Erro desconhecido');
  }

  Future<List<SeparateItemConsultationModel>> _attachUnitConversions(
    Future<List<SeparateItemConsultationModel>> itemsFuture, {
    required int codEmpresa,
    required int codSepararEstoque,
  }) {
    return _unitConversions.attachInParallel(
      itemsFuture: itemsFuture,
      codEmpresa: codEmpresa,
      codSepararEstoque: codSepararEstoque,
    );
  }

  Future<void> _loadFilteredItems() async {
    if (_separation == null) return;
    if (isLoading) {
      _silentResyncQueued = true;
      return;
    }
    final revision = ++_itemRevision;
    final rows = await _readItems();
    if (!_disposed && revision == _itemRevision) _items = rows;
  }

  Future<List<SeparateItemConsultationModel>> _readItems() async {
    final queryBuilder = QueryBuilder()
      ..equals('CodEmpresa', _separation!.codEmpresa.toString())
      ..equals('CodSepararEstoque', _separation!.codSepararEstoque.toString())
      ..allRows(thenBy: ['CodProduto']);

    _itemsFiltersController.applyToQuery(queryBuilder);

    final items = await _attachUnitConversions(
      _repository.selectConsultation(queryBuilder),
      codEmpresa: _separation!.codEmpresa,
      codSepararEstoque: _separation!.codSepararEstoque,
    );

    items.sort(_compareItemsByAddress);
    return _itemsFiltersController.applySituacaoLocal(items);
  }

  Future<void> _loadFilteredCarts() async {
    if (_separation == null) return;

    if (_loadingCarts) {
      _silentResyncQueued = true;
      return;
    }
    final revision = ++_cartRevision;
    final rows = await _readCarts();
    if (!_disposed && revision == _cartRevision) _carts = rows;
  }

  Future<List<ExpeditionCartRouteInternshipConsultationModel>> _readCarts() async {
    final queryBuilder = QueryBuilder()
      ..equals('CodEmpresa', _separation!.codEmpresa)
      ..equals('CodOrigem', _separation!.codSepararEstoque.toString())
      ..equals('Origem', ExpeditionOrigem.separacaoEstoque.code)
      ..orderByDesc('Item')
      ..allRows(thenBy: ['CodCarrinhoPercurso']);

    _cartsFiltersController.applyToQueryWithoutSituacao(queryBuilder);

    final carts = await _cartRepository.selectConsultation(queryBuilder);

    return _cartsFiltersController.applySituacaoLocal(carts)..sort((a, b) => b.item.compareTo(a.item));
  }

  // Ordena por endereço preservando o critério original desta tela:
  // itens COM endereço aparecem antes dos SEM endereço; dentro disso,
  // ordenação natural delegada a PickingUtils (RegExp compilada uma vez
  // e parsing seguro com int.tryParse). A ordem final é idêntica à
  // anterior para endereços realistas.
  static int _compareItemsByAddress(SeparateItemConsultationModel a, SeparateItemConsultationModel b) {
    final hasEnderecoA = a.enderecoDescricao?.isNotEmpty == true;
    final hasEnderecoB = b.enderecoDescricao?.isNotEmpty == true;

    if (hasEnderecoA && !hasEnderecoB) return -1;
    if (!hasEnderecoA && hasEnderecoB) return 1;

    return PickingUtils.compareByAddress(a.enderecoDescricao, b.enderecoDescricao);
  }

  Future<void> _reloadCancellation() async {
    if (_disposed) return;
    // Apenas a reconciliação do documento, percurso e recibo atualiza a separação.
    await Future.wait<void>([_loadFilteredItems(), _loadFilteredCarts()]);
    _safeNotifyListeners();
  }

  Future<bool> cancelCart(CartStage cart, Future<bool> Function(CartCancellation) confirm) async {
    if (_disposed || documentBlocked || _isCancelling) return false;
    _isCancelling = true;
    _cancellingCartId = cart.codCarrinho;
    _lastCancelError = null;
    _safeNotifyListeners();
    try {
      final cancel = locator<CancelCartUseCase>();
      final request = (await cancel.prepare(cart)).getOrThrow();
      if (_disposed || documentBlocked || !await confirm(request) || _disposed || documentBlocked) return false;
      final result = await cancel(request);
      final error = result.exceptionOrNull();
      if (error != null) _lastCancelError = AppFailure.forUser(error);
      try {
        final confirmed = error == null || (error is CartReconciliationFailure && error.cartConfirmed);
        final review = await locator<CartCancellationReview>().check(request, confirmed: confirmed);
        if (error != null && error is! CartReconciliationFailure) _lastCancelError = '$_lastCancelError $review';
      } catch (e) {
        _lastCancelError =
            '${_lastCancelError ?? "Cancelamento confirmado."} Falha na conferência: ${AppFailure.forUser(e)} Não repita sem verificar.';
      }
    } catch (e) {
      _lastCancelError = AppFailure.forUser(e);
    } finally {
      try {
        await _reloadCancellation();
      } catch (e) {
        _lastCancelError = '${_lastCancelError ?? "Confira o carrinho."} Falha ao atualizar: ${AppFailure.forUser(e)}';
      }
      _isCancelling = false;
      _cancellingCartId = null;
      _safeNotifyListeners();
    }
    return _lastCancelError == null;
  }

  void startCartEventMonitoring() {
    if (_disposed) return;
    _registerCartEventListener();
  }

  void stopCartEventMonitoring() {
    if (_disposed) return;
    _unregisterCartEventListener();
  }

  void _registerCartEventListener() {
    if (_disposed || _cartEventListenersRegistered) return;

    try {
      // Ver SeparationViewModel: [EventServiceImpl] filtra Session == socket atual se allEvent=false.
      _cartEventRepository.addListener(
        EventListenerModel(id: _cartInsertListenerId, event: Event.insert, callback: _onCartEvent, allEvent: true),
      );

      _cartEventRepository.addListener(
        EventListenerModel(
          id: _cartUpdateListenerId,
          event: Event.update,
          callback: _onCartEvent,
          refreshBalance: _refreshBalance,
          allEvent: true,
        ),
      );

      _cartEventRepository.addListener(
        EventListenerModel(id: _cartDeleteListenerId, event: Event.delete, callback: _onCartEvent, allEvent: true),
      );

      _cartEventListenersRegistered = true;
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao registrar evento de carrinho', tag: 'SeparationItemsVM', error: e);
      }
    }
  }

  void _unregisterCartEventListener() {
    if (!_cartEventListenersRegistered) return;

    try {
      _cartEventRepository.removeListeners([_cartInsertListenerId, _cartUpdateListenerId, _cartDeleteListenerId]);
      _cartEventListenersRegistered = false;
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao desregistrar evento de carrinho', tag: 'SeparationItemsVM', error: e);
      }
    }
  }

  Future<void> _refreshBalance(int company, int document) async {
    if (_disposed || _separation?.codEmpresa != company || _separation?.codSepararEstoque != document) return;
    var applied = false;
    await resyncVisibleDataSilently(onApplied: () => applied = true);
    if (!_disposed && !applied) throw StateError('Releitura dos saldos pendente.');
  }

  void _onCartEvent(BasicEventModel event) {
    if (_disposed) return;

    try {
      _processCartEventData(event);
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao processar evento de carrinho', tag: 'SeparationItemsVM', error: e);
      }
    }
  }

  void _processCartEventData(BasicEventModel event) {
    if (event.data == null || _separation == null) return;

    try {
      if (event.data is Map<String, dynamic>) {
        final dataMap = event.data as Map<String, dynamic>;
        final document = dataMap['Separation'];
        final documentRefresh =
            dataMap['FinalizationRoute'] is int &&
            document is Map<String, dynamic> &&
            document['CodEmpresa'] == _separation?.codEmpresa &&
            document['CodSepararEstoque'] == _separation?.codSepararEstoque;
        if (documentRefresh || _eventAffectsCurrentVisibleCarts(dataMap)) {
          if (document is Map<String, dynamic> &&
              document['CodEmpresa'] == _separation?.codEmpresa &&
              document['CodSepararEstoque'] == _separation?.codSepararEstoque) {
            updateSeparation(SeparateConsultationModel.fromJson(document));
          }
          unawaited(resyncVisibleDataSilently());
        }
      }
    } catch (e) {
      if (kDebugMode) {
        AppLogger.error('Erro ao processar evento de carrinho', tag: 'SeparationItemsVM', error: e);
      }
    }
  }

  bool _eventAffectsCurrentVisibleCarts(Map<String, dynamic> dataMap) {
    final bulk = dataMap['BulkSeparation'];
    if (bulk is Map) {
      return bulk['CodEmpresa'] == _separation?.codEmpresa &&
          bulk['CodSepararEstoque'] == _separation?.codSepararEstoque;
    }
    final mutations = dataMap['Mutation'];
    if (mutations is List) {
      for (final mutation in mutations) {
        if (mutation is! Map<String, dynamic>) continue;
        final cartData = ExpeditionCartRouteInternshipConsultationModel.fromJson(mutation);
        if (_affectsCurrentVisibleCarts(cartData)) {
          return true;
        }
      }
      return false;
    }

    final cartData = ExpeditionCartRouteInternshipConsultationModel.fromJson(dataMap);
    return _affectsCurrentVisibleCarts(cartData);
  }

  bool _affectsCurrentVisibleCarts(ExpeditionCartRouteInternshipConsultationModel cartData) {
    final separation = _separation;
    if (separation == null || separation.codEmpresa != cartData.codEmpresa) {
      return false;
    }

    if (_findCartIndex(cartData) != -1) {
      return true;
    }

    if (cartData.origem != ExpeditionOrigem.separacaoEstoque) {
      return false;
    }

    return cartData.codOrigem == separation.codSepararEstoque;
  }

  int _findCartIndex(ExpeditionCartRouteInternshipConsultationModel cartData) {
    return _carts.indexWhere(
      (c) =>
          c.codEmpresa == cartData.codEmpresa &&
          c.codCarrinhoPercurso == cartData.codCarrinhoPercurso &&
          c.item == cartData.item,
    );
  }
}
