import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_coverage.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/core/utils/picking_utils.dart';
import 'package:data7_expedicao/core/metrics/metrics_collector.dart';
import 'package:data7_expedicao/domain/models/picking_state.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/domain/models/separation_item_status.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/filter/pending_products_filters_model.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/cart_event_listener_controller.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_filters_controller.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_metrics_recorder.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_pending_operations_tracker.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/next_item_cache_manager.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_item_loader.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_add_item_coordinator.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/core/validation/common/socket_validation_helper.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/core/services/barcode_validation_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/picking_scan_result.dart';
export 'package:data7_expedicao/presentation/viewmodels/picking_scan_result.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/separate_item_unit_conversions_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_scan_resolver.dart';

class CardPickingViewModel extends ChangeNotifier {
  final IStockShortagePendingStore? _shortageStore;
  final IAppConfigService? _shortageConfig;
  Future<bool> _hasShortagePending([String? item]) async {
    final store = _shortageStore;
    final config = _shortageConfig;
    final cart = _cart;
    if (store == null || config == null || cart == null) return false;
    final user = (await _userSessionService.loadUserSession())?.userSystemModel;
    if (user == null) throw const StockShortageFailure('Operador não identificado.');
    final scope = '${config.getApiConfig().fullUrl}|${user.codUsuario}';
    return item == null
        ? store.hasPending(scope, cart.codEmpresa, cart.codOrigem)
        : await store.read(scope, StockShortageLine(cart.codEmpresa, cart.codOrigem, item)) != null;
  }

  bool _isShortageScreenOpen = false;
  bool get isShortageScreenOpen => _isShortageScreenOpen;
  void setShortageScreenOpen(bool value) {
    _isShortageScreenOpen = value;
    if (!_disposed) notifyListeners();
  }

  static const String _cartInSeparationCode = 'EM SEPARACAO';
  static const String _cartSeparatingCode = 'SEPARANDO';

  final BasicConsultationRepository<SeparateItemConsultationModel> _repository;
  final BasicRepository<ExpeditionSectorStockModel> _sectorStockRepository;
  final IFiltersStorageService _filtersStorage;

  final AddItemSeparationUseCase _addItemSeparationUseCase;
  final SaveSeparationCartUseCase _saveSeparationCartUseCase;

  final IUserSessionService _userSessionService;
  final ISocketConnectionPort? _socket;
  final SocketValidationResult Function() _validateSocketStateFn;

  final SeparateCartInternshipEventRepository _cartEventRepository;
  late final CartEventListenerController _cartEventController;
  final ShelfScanningService _shelfScanningService;
  final PickingStateManager _stateManager;
  final CartValidationService _cartValidationService;
  final PickingMetricsRecorder _metrics;
  final PickingScanResolver _scanResolver = const PickingScanResolver();

  ExpeditionCartRouteInternshipConsultationModel? _cart;
  ExpeditionCartRouteInternshipConsultationModel? get cart => _cart;

  UserSystemModel? _userModel;
  UserSystemModel? get userModel => _userModel;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _hasError = false;
  bool get hasError => _hasError;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  List<SeparateItemConsultationModel> _items = [];
  List<SeparateItemConsultationModel>? _itemsUnmodifiable;

  List<SeparateItemConsultationModel> get items {
    _itemsUnmodifiable ??= List.unmodifiable(_items);
    return _itemsUnmodifiable!;
  }

  bool get hasItems => _items.isNotEmpty;

  final NextItemCacheManager _nextItemCacheManager = NextItemCacheManager();

  String? get lastScannedAddress => _shelfScanningService.lastScannedAddress;

  SeparateItemConsultationModel? get nextItem => _nextItemCacheManager.current;

  final PickingPendingOperationsTracker _pendingOperations = PickingPendingOperationsTracker();
  late final PickingAddItemCoordinator _addItemCoordinator;

  final StreamController<OperationError> _errorController = StreamController<OperationError>.broadcast();

  Stream<OperationError> get operationErrors => _errorController.stream;

  bool get hasItemsForUserSector {
    if (_items.isEmpty) return false;

    final userSectorCode = _userModel?.codSetorEstoque;

    if (userSectorCode == null || userSectorCode == 0) return true;

    return _items.any((item) => (item.codSetorEstoque ?? 0) == 0 || item.codSetorEstoque == userSectorCode);
  }

  PickingState get pickingState => _stateManager.pickingState;

  int get totalItems => _stateManager.totalItems;
  int get completedItems => _items.where((item) => isItemCompleted(item.item)).length;
  double get progress => totalItems == 0 ? 0 : completedItems / totalItems;
  bool get isPickingComplete => totalItems > 0 && completedItems == totalItems;

  bool _operatorChanged = false;
  bool get operatorChanged => _operatorChanged;

  static bool samePickingAccess(UserSystemModel? current, UserSystemModel? expected) =>
      current != null &&
      expected != null &&
      current.codUsuario == expected.codUsuario &&
      current.ativo == expected.ativo &&
      current.codEmpresa == expected.codEmpresa &&
      current.codSetorEstoque == expected.codSetorEstoque &&
      current.permiteSepararForaSequencia == expected.permiteSepararForaSequencia &&
      current.visualizaTodasSeparacoes == expected.visualizaTodasSeparacoes &&
      current.expedicaoObrigaEscanearPrateleira == expected.expedicaoObrigaEscanearPrateleira &&
      current.editaCarrinhoOutroUsuario == expected.editaCarrinhoOutroUsuario &&
      current.salvaCarrinhoOutroUsuario == expected.salvaCarrinhoOutroUsuario &&
      current.excluiCarrinhoOutroUsuario == expected.excluiCarrinhoOutroUsuario;

  void invalidateOperator() {
    if (_disposed || _operatorChanged) return;
    _operatorChanged = true;
    _stageRevision++;
    _stageVerified = false;
    _shelfScanningService.resetScannedAddress();
    _setError('Operador alterado. Volte à lista e reabra o carrinho.');
  }

  bool _matchesOperator(UserSystemModel? user) {
    if (_disposed || _operatorChanged) return false;
    if (!samePickingAccess(user, _userModel)) {
      invalidateOperator();
      return false;
    }
    return true;
  }

  Future<bool> verifyOperator() async {
    final revision = _stageRevision;
    if (_disposed || _operatorChanged) return false;
    try {
      final user = (await _userSessionService.loadUserSession())?.userSystemModel;
      return revision == _stageRevision && _matchesOperator(user);
    } catch (error, stack) {
      AppLogger.warning('Falha ao verificar operador', tag: 'CardPickingViewModel', error: error, stackTrace: stack);
      if (revision != _stageRevision) return false;
      invalidateOperator();
      return false;
    }
  }

  bool get isCartInSeparationStatus {
    return !_blocked && !_hasError && _hasSeparationStatus;
  }

  bool get _hasSeparationStatus =>
      _cart?.situacao.code == _cartInSeparationCode || _cart?.situacao.code == _cartSeparatingCode;

  bool get hasCartStatusChanged => _cartStatusChanged;

  bool get requiresShelfScanning => _shelfScanningService.requiresShelfScanning(_userModel);

  bool get hasPendingOperations {
    if (_items.isEmpty) return false;

    return pickingState.hasAnyPendingOperations() || _pendingOperations.isNotEmpty;
  }

  int _countPendingOperations() {
    if (_items.isEmpty) return 0;

    return pickingState.getTotalPendingOperations();
  }

  bool _disposed = false;

  // B12: locks contra reentrancy em operacoes irreversiveis.
  // Dart eh single-threaded — a checagem `if (_x)` + atribuicao `_x = true`
  // sao atomicas (nao ha preempcao entre elas). Isso impede que dois
  // toques rapidos no botao "Salvar/Finalizar/Cancelar" disparem duas
  // execucoes em paralelo (que poderia causar double-update no servidor
  // ou rollbacks inconsistentes em caso de falha).
  final CartEditGuard? editGuard;
  final ActiveSeparations? active;
  late final int? _identity;
  bool get documentCancelled {
    final cart = _cart;
    return cart != null && cart.origem.code == 'SE' && active?.cancelled(cart.codEmpresa, cart.codOrigem) == true;
  }

  bool get documentBlocked {
    final cart = _cart;
    return cart != null &&
        cart.origem.code == 'SE' &&
        (active?.blocked(cart.codEmpresa, cart.codOrigem) == true ||
            active?.recovery?.message((cart.codEmpresa, cart.codOrigem), cart.codCarrinho) != null);
  }

  void _documentChanged() {
    if (_identity != active?.identity) {
      invalidateOperator();
      return;
    }
    if (documentCancelled) {
      _stageVerified = false;
      _stageRevision++;
      _resyncDebounce?.cancel();
      _silentResyncQueued = false;
    }
    _safeNotifyListeners();
  }

  bool _stageVerified = false;
  int _stageRevision = 0;
  int _loadGeneration = 0;
  bool get _blocked =>
      documentBlocked ||
      _operatorChanged ||
      _requiresCartReload ||
      (editGuard != null && (!_stageVerified || _cart?.situacao.code != 'SEPARANDO'));
  bool _requiresCartReload = false;

  Future<void> _refreshStage() async {
    final current = _cart;
    final guard = editGuard;
    if (current == null || guard == null) return;
    final revision = _stageRevision;
    _stageVerified = false;
    if (_silentResyncInFlight) _safeNotifyListeners();
    final fresh = await guard.refresh(current);
    if (_disposed || revision != _stageRevision || current != _cart) return;
    if (current.situacao != fresh.situacao) _cartStatusChanged = true;
    _cart = fresh;
    _cartEventController.updateCurrentCart(fresh);
  }

  bool _isSavingCart = false;
  bool _isFinalizingPicking = false;
  bool _isCancelingPicking = false;

  /// Verdadeiro enquanto um salvamento de carrinho está em andamento.
  /// Usado para bloquear novas leituras de scan (em qualquer entry point)
  /// enquanto o save finaliza as entidades, evitando divergência UI/servidor.
  bool get isSavingCart => _isSavingCart;
  bool _silentResyncInFlight = false;
  int? _refreshRevision;
  bool get isRevalidatingCart =>
      _silentResyncInFlight &&
      !_stageVerified &&
      _refreshRevision == _stageRevision &&
      !_hasError &&
      !_operatorChanged &&
      _socket?.isConnected != false &&
      _socket?.isTrafficPaused != true;
  bool _silentResyncQueued = false;

  // Debounce para coalescer eventos de atualização do carrinho em rajada
  // (cada evento de socket disparava um resync completo). Espelha o
  // padrão de `_notificationDebounce` do SeparationViewModel.
  Timer? _resyncDebounce;
  static const Duration _resyncDebounceDuration = Duration(milliseconds: 400);

  bool _validateSocketState() {
    final validation = _validateSocketStateFn();
    return validation.isValid;
  }

  Future<Result<SaveSeparationCartSuccess>> saveCart({required ConfirmCartSave confirm}) async {
    // B12: lock contra double-save (toques rapidos no botao).
    if (_blocked) {
      return Failure(BusinessFailure(message: 'Reabra o carrinho e confira as operações anteriores.'));
    }
    if (_isSavingCart) {
      return Failure(BusinessFailure(message: 'Salvamento em andamento. Aguarde a conclusão.'));
    }

    if (_cart == null) {
      return Failure(DataFailure(message: 'Carrinho não carregado'));
    }

    if (_userModel == null) {
      return Failure(AuthFailure.unauthenticated());
    }

    final allowed = active?.beginEdit(_cart!.codEmpresa, _cart!.codOrigem);
    _isSavingCart = true;
    _safeNotifyListeners();
    try {
      // Aguarda as operações de sincronização em andamento concluírem antes
      // de validar, fechando a janela TOCTOU em que uma operação terminava
      // entre a checagem de pendências e o início do save. O timeout evita
      // travar o save indefinidamente se uma sincronização ficar pendurada;
      // a checagem de `hasPendingOperations` abaixo ainda barra o save nesse
      // caso.
      await _pendingOperations.waitForAll(timeout: const Duration(seconds: 15));
      if (_disposed) {
        return Failure(BusinessFailure(message: 'Operação cancelada.'));
      }

      if (allowed?.call() == false || _blocked) {
        return Failure(BusinessFailure(message: 'Confira a última leitura e reabra o carrinho antes de salvar.'));
      }
      if (hasPendingOperations) {
        final pendingCount = _countPendingOperations();
        return Failure(
          BusinessFailure(
            message:
                'Existem $pendingCount operação${pendingCount == 1 ? '' : 'es'} pendente${pendingCount == 1 ? '' : 's'} de sincronização. Aguarde a conclusão antes de salvar.',
          ),
        );
      }

      if (_isShortageScreenOpen || await _hasShortagePending()) {
        return Failure(BusinessFailure(message: 'Resolva a operação de falta pendente antes de salvar o carrinho.'));
      }
      if (!await verifyOperator() || _blocked) return Failure(AuthFailure.unauthenticated());
      if (allowed?.call() == false) {
        return Failure(BusinessFailure(message: 'A separação mudou. Confira o carrinho antes de salvar.'));
      }
      final validationResult = _cartValidationService.validateCartAccess(
        currentUserCode: _userModel!.codUsuario,
        cart: _cart!,
        userModel: _userModel!,
        accessType: CartAccessType.save,
      );

      if (!validationResult.canAccess) {
        var errorMessage = 'Você não tem permissão para salvar este carrinho.';

        if (validationResult.reason == CartAccessDeniedReason.differentUser) {
          errorMessage =
              'Este carrinho pertence a ${validationResult.cartOwnerName}. Você não tem permissão para salvá-lo.';
        }

        return Failure(BusinessFailure(message: errorMessage));
      }

      final saveParams = SaveSeparationCartParams(
        codUsuarioInicio: _cart!.codUsuarioInicio,
        codCarrinho: _cart!.codCarrinho,
        codEmpresa: _cart!.codEmpresa,
        codCarrinhoPercurso: _cart!.codCarrinhoPercurso,
        itemCarrinhoPercurso: _cart!.item,
        codSepararEstoque: _cart!.codOrigem,
      );

      final result = await _saveSeparationCartUseCase(
        saveParams,
        confirm: (physical, shortages) async {
          if (_disposed || !await confirm(physical, shortages)) return false;
          return await verifyOperator() &&
              allowed?.call() != false &&
              !_blocked &&
              !hasPendingOperations &&
              !_isShortageScreenOpen;
        },
      );
      final failure = result.exceptionOrNull();
      if (failure is AppFailure && failure.code == 'SAVE_CANCELLED') {
        await resyncVisibleDataSilently();
        return result;
      }
      if (!_disposed &&
          failure is AppFailure &&
          _cart?.codCarrinhoPercurso == saveParams.codCarrinhoPercurso &&
          _cart?.item == saveParams.itemCarrinhoPercurso) {
        _requiresCartReload = const {'SAVE_UNCONFIRMED', '50090', '50091', '50092'}.contains(failure.code);
        if (_blocked) {
          _cartStatusChanged = true;
          _safeNotifyListeners();
        }
        unawaited(resyncVisibleDataSilently());
      }
      return result;
    } finally {
      _isSavingCart = false;
      _safeNotifyListeners();
    }
  }

  bool _cartStatusChanged = false;

  late final PickingFiltersController _filtersController;
  late final PickingItemLoader _itemLoader;
  PendingProductsFiltersModel get filters => _filtersController.current;
  bool get hasActiveFilters => _filtersController.hasActive;

  List<ExpeditionSectorStockModel> _availableSectors = [];
  List<ExpeditionSectorStockModel>? _availableSectorsUnmodifiable;
  bool _sectorsLoaded = false;

  List<ExpeditionSectorStockModel> get availableSectors {
    _availableSectorsUnmodifiable ??= List.unmodifiable(_availableSectors);
    return _availableSectorsUnmodifiable!;
  }

  bool get sectorsLoaded => _sectorsLoaded;

  List<SeparationItemStatus> get situacaoFilterOptions => [
    SeparationItemStatus.pendente,
    SeparationItemStatus.separado,
    SeparationItemStatus.cancelado,
  ];

  bool shouldScanShelf(SeparateItemConsultationModel nextItem) {
    return _shelfScanningService.shouldScanShelf(nextItem, _userModel);
  }

  void updateScannedAddress(String address) {
    _shelfScanningService.updateScannedAddress(address);
    _safeNotifyListeners();
  }

  void resetScannedAddress() {
    _shelfScanningService.resetScannedAddress();
  }

  CardPickingViewModel.withDependencies({
    required BasicConsultationRepository<SeparateItemConsultationModel> repository,
    required BasicRepository<ExpeditionSectorStockModel> sectorStockRepository,
    required IFiltersStorageService filtersStorage,
    this.editGuard,
    this.active,
    required AddItemSeparationUseCase addItemSeparationUseCase,
    required SaveSeparationCartUseCase saveSeparationCartUseCase,
    required IUserSessionService userSessionService,
    SocketValidationResult Function()? validateSocketState,
    ISocketConnectionPort? socket,
    required SeparateCartInternshipEventRepository cartEventRepository,
    required ShelfScanningService shelfScanningService,
    required PickingStateManager stateManager,
    required CartValidationService cartValidationService,
    required SeparateItemUnitConversionsService unitConversions,
    MetricsCollector? metricsCollector,
    IStockShortagePendingStore? shortageStore,
    IAppConfigService? shortageConfig,
  }) : _shortageStore = shortageStore,
       _shortageConfig = shortageConfig,
       _socket = socket,
       _repository = repository,
       _sectorStockRepository = sectorStockRepository,
       _filtersStorage = filtersStorage,
       _addItemSeparationUseCase = addItemSeparationUseCase,
       _saveSeparationCartUseCase = saveSeparationCartUseCase,
       _userSessionService = userSessionService,
       _validateSocketStateFn = validateSocketState ?? SocketValidationHelper.validateSocketState,
       _cartEventRepository = cartEventRepository,
       _shelfScanningService = shelfScanningService,
       _stateManager = stateManager,
       _cartValidationService = cartValidationService,
       _metrics = PickingMetricsRecorder(collector: metricsCollector) {
    _cartEventController = CartEventListenerController(
      eventRepository: _cartEventRepository,
      onCartUpdated: _handleCartUpdate,
      refreshBalance: _refreshBalance,
      refreshScan: _refreshScan,
      onProcessingError: _setError,
    );
    _filtersController = PickingFiltersController(storage: _filtersStorage, onChanged: _safeNotifyListeners);
    _itemLoader = PickingItemLoader(
      repository: _repository,
      unitConversions: unitConversions,
      filtersController: _filtersController,
    );
    _addItemCoordinator = _buildAddItemCoordinator();
    _identity = active?.identity;
    active?.observe(this, _documentChanged);
    _socket?.addListener(_onSocketStateChanged);
  }

  void _onSocketStateChanged() {
    if (editGuard != null) {
      _stageVerified = false;
      _stageRevision++;
      _safeNotifyListeners();
      if (_socket?.isConnected == true && _socket?.isTrafficPaused == false) unawaited(resyncVisibleDataSilently());
    }
    if (_socket?.isTrafficPaused != true) return;
    _resyncDebounce?.cancel();
    _resyncDebounce = null;
    _silentResyncQueued = false;
  }

  PickingAddItemCoordinator _buildAddItemCoordinator() {
    return PickingAddItemCoordinator(
      requiresReload: () => _blocked,
      onConflict: (params) {
        final current = _cart;
        if (current == null ||
            current.codEmpresa != params.codEmpresa ||
            current.codOrigem != params.codSepararEstoque ||
            current.codCarrinhoPercurso != params.codCarrinhoPercurso ||
            current.item != params.itemCarrinhoPercurso) {
          return;
        }
        _requiresCartReload = true;
        _cartStatusChanged = true;
        _silentResyncQueued = true;
      },
      addItemSeparationUseCase: _addItemSeparationUseCase,
      stateManager: _stateManager,
      pendingOperations: _pendingOperations,
      isDisposed: () => _disposed,
      notifyListeners: _notifyPickingStateChanged,
      scheduleQueuedResync: _scheduleQueuedResyncIfReady,
      notifyOperationError: _notifyOperationError,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    active?.remove(this);
    _socket?.removeListener(_onSocketStateChanged);
    _resyncDebounce?.cancel();
    _cartEventController.dispose();
    _errorController.close();
    BarcodeValidationService.clearCaches();
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _notifyPickingStateChanged() {
    if (_disposed) return;
    _nextItemCacheManager.update(_items, isItemCompleted);
    _safeNotifyListeners();
  }

  void _setError(String message) {
    _hasError = true;
    _errorMessage = message;
    _safeNotifyListeners();
  }

  Future<void> initializeCart(ExpeditionCartRouteInternshipConsultationModel cart, {UserSystemModel? userModel}) async {
    if (_disposed || _operatorChanged) return;

    final generation = ++_loadGeneration;
    final revision = ++_stageRevision;
    try {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
      _stageVerified = false;
      _cart = cart;
      if (cart.origem.code == 'SE') active?.edit(this, cart.codEmpresa, cart.codOrigem);
      _userModel = userModel;
      _cartStatusChanged = false;
      _requiresCartReload = false;
      _shelfScanningService.resetScannedAddress();

      BarcodeValidationService.clearCaches();
      _nextItemCacheManager.clear();

      _safeNotifyListeners();
      await Future<void>.delayed(Duration.zero);
      if (_disposed || generation != _loadGeneration) return;

      startCartEventMonitoring();
      if (revision != _stageRevision) return;
      await _refreshStage();
      if (_disposed || revision != _stageRevision) return;
      await _filtersController.loadSaved();
      if (_disposed || revision != _stageRevision) return;
      await _loadFilteredItems();
      if (revision != _stageRevision || !await verifyOperator() || revision != _stageRevision) return;
      _stageVerified = true;
    } catch (e, stackTrace) {
      if (_disposed || revision != _stageRevision) return;
      AppLogger.error(
        'Falha ao inicializar dados do picking',
        tag: 'CardPickingViewModel',
        error: e,
        stackTrace: stackTrace,
      );
      _setError(
        AppFailure.forUser(e, fallback: 'Não foi possível carregar o picking. Tente novamente ou volte à separação.'),
      );
    } finally {
      if (generation == _loadGeneration) {
        _isLoading = false;
        _safeNotifyListeners();
        _scheduleQueuedResyncIfReady();
      }
    }
  }

  SeparateItemConsultationModel? shouldShowInitialShelfScan() {
    return _shelfScanningService.shouldShowInitialShelfScan(
      _items,
      _userModel,
      () => _nextItemCacheManager.currentOrCompute(_items, isItemCompleted),
    );
  }

  /// Resolve um scan delegando ao [PickingScanResolver] (regra de negócio
  /// pura). O viewmodel apenas fornece o state atual via parâmetros.
  ScanProcessResult processScan({
    required String barcode,
    required num inputQuantity,
    required bool isCartInSeparation,
  }) {
    final nextItem = _nextItemCacheManager.currentOrCompute(_items, isItemCompleted);
    return _scanResolver.resolve(
      barcode: barcode,
      inputQuantity: inputQuantity,
      isCartInSeparation: isCartInSeparation,
      items: _items,
      nextItem: nextItem,
      userSectorCode: _userModel?.codSetorEstoque,
      requiresShelfScanning: requiresShelfScanning,
      shouldScanShelfFor: shouldScanShelf,
      lastScannedAddress: lastScannedAddress,
      onShelfAddressMatched: updateScannedAddress,
      isItemCompleted: isItemCompleted,
      getPickedQuantity: _stateManager.getPickedQuantity,
      exactPicked: picked,
      onScanRecorded: (b, t, s, e) => _metrics.recordScan(barcode: b, startTime: t, success: s, errorMessage: e),
      allowOutOfSequence: _userModel?.canSeparateOutOfSequence ?? false,
    );
  }

  Future<AddItemSeparationResult> addScannedItem({required String itemId, required num quantity}) async {
    if (_disposed) return AddItemSeparationResult.error('ViewModel foi descartado');
    if (_cart == null) return AddItemSeparationResult.error('Carrinho não inicializado');
    final allowed = active?.beginEdit(_cart!.codEmpresa, _cart!.codOrigem);
    if (_blocked) {
      return AddItemSeparationResult.error('Reabra o carrinho e confira as operações anteriores.');
    }
    if (_isSavingCart) return AddItemSeparationResult.error('Salvamento em andamento. Aguarde a conclusão.');

    try {
      if (_isShortageScreenOpen || await _hasShortagePending(itemId)) {
        return AddItemSeparationResult.error('Resolva a operação de falta antes de coletar esta linha.');
      }
      final item = _findItemByItemId(itemId);
      if (item == null) return AddItemSeparationResult.error('Produto não encontrado neste carrinho');

      final futures = <Future<dynamic>>[
        _userSessionService.loadUserSession(),
        Future<SocketValidationResult>(_validateSocketStateFn),
      ];

      final results = await Future.wait(futures);
      final appUser = results[0] as dynamic;
      final socketValidation = results[1] as SocketValidationResult;

      if (appUser?.userSystemModel == null) {
        return AddItemSeparationResult.error('Usuário não autenticado');
      }

      if (!socketValidation.isValid) {
        return AddItemSeparationResult.error('Socket não está pronto: ${socketValidation.errorMessage}');
      }

      final userSystem = appUser.userSystemModel;
      if (allowed?.call() == false || !_matchesOperator(userSystem) || _blocked || _isSavingCart || _disposed) {
        return AddItemSeparationResult.error('Operação interrompida. Confira a situação do carrinho.');
      }
      final sessionId = socketValidation.sessionId!;

      if (quantity <= 0 ||
          quantity > 9999.9999 ||
          StockShortageQuantity.parse(
                quantity.toString(),
              ).compareTo(item.physicalTarget.remainingAfter(picked(itemId))) >
              0) {
        return AddItemSeparationResult.error('A quantidade excede o saldo disponível após considerar a falta.');
      }

      final params = AddItemSeparationParams(
        codEmpresa: _cart!.codEmpresa,
        codSepararEstoque: _cart!.codOrigem,
        sessionId: sessionId,
        codCarrinhoPercurso: _cart!.codCarrinhoPercurso,
        itemCarrinhoPercurso: _cart!.item,
        itemSepararEstoque: item.item,
        codSeparador: userSystem.codUsuario,
        nomeSeparador: userSystem.nomeUsuario,
        codProduto: item.codProduto,
        codUnidadeMedida: item.codUnidadeMedida,
        quantidade: quantity.toDouble(),
      );

      final timestamp = DateTime.now();
      _updateLocalPickingStateOptimistic(item.item, quantity, timestamp);
      _nextItemCacheManager.update(_items, isItemCompleted);

      _addItemCoordinator.executeAsyncAddItem(params, userSystem, item.item, quantity, timestamp, allowed: allowed);

      return AddItemSeparationResult.success('Item adicionado: $quantity unidades', addedQuantity: quantity.toDouble());
    } catch (e) {
      return AddItemSeparationResult.error(AppFailure.forUser(e, fallback: 'Não foi possível adicionar o item.'));
    }
  }

  void _updateLocalPickingStateOptimistic(String itemId, num quantity, DateTime timestamp) {
    if (_disposed) return;
    _stateManager.updateItemQuantityAndAddPending(itemId, quantity, timestamp);
    _notifyPickingStateChanged();
  }

  void updatePickedQuantity(String itemId, num quantity) {
    if (_disposed) return;
    _stateManager.updateItemQuantity(itemId, quantity);

    _nextItemCacheManager.update(_items, isItemCompleted);
    _safeNotifyListeners();
  }

  Future<AddItemSeparationResult> updatePickedQuantityWithSync(String itemId, num newQuantity) =>
      updateExactWithSync(itemId, StockShortageQuantity.parse(newQuantity.toString()));

  Future<AddItemSeparationResult> updateExactWithSync(String itemId, StockShortageQuantity newQuantity) async {
    if (_disposed) return AddItemSeparationResult.error('ViewModel foi descartado');
    if (_cart == null) return AddItemSeparationResult.error('Carrinho não inicializado');
    final allowed = active?.beginEdit(_cart!.codEmpresa, _cart!.codOrigem);
    if (_blocked) {
      return AddItemSeparationResult.error('Reabra o carrinho e confira as operações anteriores.');
    }
    if (_isSavingCart) return AddItemSeparationResult.error('Salvamento em andamento. Aguarde a conclusão.');

    final item = _findItemByItemId(itemId);
    if (item == null) return AddItemSeparationResult.error('Item não encontrado');

    final currentQuantity = picked(itemId);
    if (newQuantity == currentQuantity) {
      return AddItemSeparationResult.success('Quantidade mantida', addedQuantity: 0);
    }

    if (newQuantity.compareTo(currentQuantity) < 0) {
      return AddItemSeparationResult.error(
        'Redução de quantidade não é suportada nesta tela. Exclua a separação e refaça com a nova quantidade.',
      );
    }

    final delta = newQuantity.remainingAfter(currentQuantity).numeric;
    try {
      if (_isShortageScreenOpen || await _hasShortagePending(itemId)) {
        return AddItemSeparationResult.error('Resolva a operação de falta antes de alterar esta linha.');
      }
      final futures = <Future<dynamic>>[
        _userSessionService.loadUserSession(),
        Future<SocketValidationResult>(_validateSocketStateFn),
      ];
      final results = await Future.wait(futures);
      final appUser = results[0] as dynamic;
      final socketValidation = results[1] as SocketValidationResult;

      if (appUser?.userSystemModel == null) {
        return AddItemSeparationResult.error('Usuário não autenticado');
      }
      if (!socketValidation.isValid) {
        return AddItemSeparationResult.error('Socket não está pronto: ${socketValidation.errorMessage}');
      }

      final userSystem = appUser.userSystemModel;
      if (allowed?.call() == false || !_matchesOperator(userSystem) || _blocked || _isSavingCart || _disposed) {
        return AddItemSeparationResult.error('Operação interrompida. Confira a situação do carrinho.');
      }
      final sessionId = socketValidation.sessionId!;

      if (picked(itemId) != currentQuantity || delta > 9999.9999 || newQuantity.compareTo(item.physicalTarget) > 0) {
        return AddItemSeparationResult.error('A quantidade excede o saldo disponível após considerar a falta.');
      }

      _stateManager.updateExact(itemId, newQuantity);
      _nextItemCacheManager.update(_items, isItemCompleted);
      _safeNotifyListeners();

      final params = AddItemSeparationParams(
        codEmpresa: _cart!.codEmpresa,
        codSepararEstoque: _cart!.codOrigem,
        sessionId: sessionId,
        codCarrinhoPercurso: _cart!.codCarrinhoPercurso,
        itemCarrinhoPercurso: _cart!.item,
        itemSepararEstoque: item.item,
        codSeparador: userSystem.codUsuario,
        nomeSeparador: userSystem.nomeUsuario,
        codProduto: item.codProduto,
        codUnidadeMedida: item.codUnidadeMedida,
        quantidade: delta.toDouble(),
      );

      final timestamp = DateTime.now();
      _stateManager.addPendingOperation(itemId, delta, timestamp);
      _safeNotifyListeners();

      _addItemCoordinator.executeAsyncAddItem(params, userSystem, itemId, delta, timestamp, allowed: allowed);

      return AddItemSeparationResult.success(
        'Quantidade atualizada: +$delta unidades',
        addedQuantity: delta.toDouble(),
      );
    } catch (e) {
      _stateManager.updateExact(itemId, currentQuantity);
      _nextItemCacheManager.update(_items, isItemCompleted);
      _safeNotifyListeners();
      return AddItemSeparationResult.error(
        AppFailure.forUser(e, fallback: 'Não foi possível sincronizar a quantidade.'),
      );
    }
  }

  void completeItem(String itemId) {
    if (_disposed) return;
    _stateManager.completeItem(itemId);

    _nextItemCacheManager.update(_items, isItemCompleted);
    _safeNotifyListeners();
  }

  StockShortageQuantity picked(String itemId) => _stateManager.picked(itemId);

  num getPickedQuantity(String itemId) => _stateManager.getPickedQuantity(itemId);

  bool isItemCompleted(String itemId) {
    return _stateManager.isItemCompleted(itemId);
  }

  num get maxQuantityForNextItem => _nextItemCacheManager.maxQuantity(picked);

  Future<bool> finalizePicking() async {
    if (_disposed) return false;
    // B12: lock contra reentrancy (toques rapidos no botao).
    if (_isFinalizingPicking) return false;
    _isFinalizingPicking = true;

    try {
      _isLoading = true;
      _safeNotifyListeners();

      if (!isPickingComplete) {
        _hasError = true;
        _errorMessage = 'Não é possível finalizar: ainda há itens pendentes de separação';
        return false;
      }

      if (!_validateSocketState()) {
        _hasError = true;
        _errorMessage = 'Socket não está conectado. Verifique sua conexão.';
        return false;
      }

      final appUser = await _userSessionService.loadUserSession();
      if (_disposed) return false;
      if (appUser?.userSystemModel == null) {
        _hasError = true;
        _errorMessage = 'Usuário não autenticado';
        return false;
      }

      return true;
    } catch (e) {
      _hasError = true;
      _errorMessage = AppFailure.forUser(e, fallback: 'Erro ao finalizar picking.');
      return false;
    } finally {
      _isFinalizingPicking = false;
      _isLoading = false;
      _safeNotifyListeners();
    }
  }

  Future<bool> cancelPicking() async {
    if (_disposed) return false;
    // B12: lock contra reentrancy (toques rapidos no botao).
    if (_isCancelingPicking) return false;
    _isCancelingPicking = true;

    try {
      _isLoading = true;
      _safeNotifyListeners();

      if (!_validateSocketState()) {
        _hasError = true;
        _errorMessage = 'Socket não está conectado. Verifique sua conexão.';
        return false;
      }

      final appUser = await _userSessionService.loadUserSession();
      if (_disposed) return false;
      if (appUser?.userSystemModel == null) {
        _hasError = true;
        _errorMessage = 'Usuário não autenticado';
        return false;
      }

      return true;
    } catch (e) {
      _hasError = true;
      _errorMessage = AppFailure.forUser(e, fallback: 'Erro ao cancelar picking.');
      return false;
    } finally {
      _isCancelingPicking = false;
      _isLoading = false;
      _safeNotifyListeners();
    }
  }

  Future<void> refresh() async {
    if (_disposed || _cart == null) return;

    _shelfScanningService.resetScannedAddress();

    _nextItemCacheManager.clear();

    final cart = _cart!;
    if (cart.origem.code == 'SE') await active?.recovery?.refresh((cart.codEmpresa, cart.codOrigem));
    if (!_disposed && !_operatorChanged && identical(cart, _cart)) await initializeCart(cart, userModel: _userModel);
  }

  Future<void> retry() async {
    if (_disposed || _operatorChanged || _cart == null) return;

    _hasError = false;
    _errorMessage = null;
    final cart = _cart!;
    if (cart.origem.code == 'SE') await active?.recovery?.refresh((cart.codEmpresa, cart.codOrigem));
    if (!_disposed && !_operatorChanged && identical(cart, _cart)) await initializeCart(cart, userModel: _userModel);
  }

  Future<void> resyncVisibleDataSilently() async {
    if (_disposed || _operatorChanged || _cart == null || _socket?.isTrafficPaused == true) return;

    if (_silentResyncInFlight) {
      _silentResyncQueued = true;
      return;
    }

    if (_isLoading || hasPendingOperations) {
      _silentResyncQueued = true;
      return;
    }

    _silentResyncInFlight = true;
    final revision = _stageRevision;
    _refreshRevision = revision;
    try {
      await _refreshStage();
      if (_disposed || revision != _stageRevision) return;
      final items = await _itemLoader.fetchFilteredItems(
        cart: _cart,
        userSectorCode: _userModel?.codSetorEstoque,
        includeUnitConversions: _hasSeparationStatus,
      );
      if (revision != _stageRevision || !await verifyOperator() || revision != _stageRevision) return;

      _hasError = false;
      _errorMessage = null;
      _stageVerified = true;
      _applyLoadedItems(items);
    } catch (e, stackTrace) {
      if (_disposed || revision != _stageRevision) return;
      if (editGuard != null) {
        _stageVerified = false;
        _setError(AppFailure.forUser(e, fallback: 'Confira o carrinho antes de continuar.'));
      }
      AppLogger.debug(
        'Falha no resync silencioso do picking',
        tag: 'CardPickingViewModel',
        error: e,
        stackTrace: stackTrace,
      );
    } finally {
      if (!_disposed) {
        _silentResyncInFlight = false;
        _refreshRevision = null;
        if (_silentResyncQueued) {
          _silentResyncQueued = false;
          unawaited(resyncVisibleDataSilently());
        }
      }
    }
  }

  Future<void>? _sectorRequest;

  Future<void> loadAvailableSectors() =>
      _sectorRequest ??= _loadAvailableSectors().whenComplete(() => _sectorRequest = null);

  Future<void> _loadAvailableSectors() async {
    if (_disposed || _sectorsLoaded) return;

    try {
      final sectors = await _sectorStockRepository.select(
        QueryBuilder().allRows(orderField: 'Descricao', thenBy: ['CodSetorEstoque']),
      );
      if (_disposed) return;

      _availableSectorsUnmodifiable = null;
      _availableSectors = sectors;
      _sectorsLoaded = true;
      _safeNotifyListeners();
    } catch (e, stack) {
      if (_disposed) return;
      AppLogger.warning('Falha ao carregar setores', tag: 'CardPickingViewModel', error: e, stackTrace: stack);
      _availableSectorsUnmodifiable = null;
      _availableSectors = [];
      _sectorsLoaded = false;
    }
  }

  Future<void> applyFilters(PendingProductsFiltersModel filters) async {
    if (_disposed) return;

    try {
      await _filtersController.apply(filters);
      await _loadFilteredItems();
      if (_disposed) return;
      _safeNotifyListeners();
    } catch (e) {
      _setError(AppFailure.forUser(e, fallback: 'Erro ao aplicar filtros.'));
    }
  }

  Future<void> clearFilters() async {
    if (_disposed) return;

    try {
      await _filtersController.clear();
      await _loadFilteredItems();
      if (_disposed) return;
      _safeNotifyListeners();
    } catch (e) {
      _setError(AppFailure.forUser(e, fallback: 'Erro ao limpar filtros.'));
    }
  }

  Future<void> _loadFilteredItems() async {
    if (_cart == null) return;

    final revision = _stageRevision;
    final items = await _itemLoader.fetchFilteredItems(
      cart: _cart,
      userSectorCode: _userModel?.codSetorEstoque,
      includeUnitConversions: _hasSeparationStatus,
    );
    if (_disposed || revision != _stageRevision) return;
    _applyLoadedItems(items);
  }

  void startCartEventMonitoring() {
    if (_disposed || _cart == null) return;
    _cartEventController.start(_cart!);
  }

  void stopCartEventMonitoring() {
    if (_disposed) return;
    _cartEventController.stop();
  }

  Future<void> _refreshScan(SeparateItemModel line) async {
    final cart = _cart;
    if (_disposed ||
        cart == null ||
        cart.origem.code != 'SE' ||
        cart.codEmpresa != line.codEmpresa ||
        cart.codOrigem != line.codSepararEstoque) {
      return;
    }
    if (!hasPendingOperations) return _refreshBalance(line.codEmpresa, line.codSepararEstoque);
    final revision = _stageRevision;
    if (!await verifyOperator() || revision != _stageRevision || _disposed || _isLoading || _silentResyncInFlight) {
      throw StateError('Grade alterada durante a bipagem.');
    }
    final current = _items.singleWhere((item) => item.item == line.item);
    if (current.codProduto != line.codProduto ||
        current.codUnidadeMedida != line.codUnidadeMedida ||
        current.exactQuantity != line.exactQuantity ||
        current.codEmpresa != line.codEmpresa ||
        current.codSepararEstoque != line.codSepararEstoque) {
      throw StateError('Linha divergente após a bipagem.');
    }
    final updated = current.copyWith(
      reviewed: StockShortageCoverage(
        demand: line.exactQuantity,
        physical: line.exactPhysical,
        shortage: line.exactShortage,
      ),
    );
    _items = [
      for (final item in _items)
        if (identical(item, current)) updated else item,
    ];
    _itemsUnmodifiable = null;
    _stateManager.reviewedScan(updated);
    _nextItemCacheManager.update(_items, isItemCompleted);
    _safeNotifyListeners();
  }

  /// Callback do `CartEventListenerController` quando chega evento de
  /// atualização do mesmo carrinho (filtrado pelo controller).
  /// Aqui aplicamos a regra de UI: só notificamos se a situação mudou.
  Future<void> _refreshBalance(int company, int document) async {
    final cart = _cart;
    if (_disposed ||
        cart == null ||
        cart.origem.code != 'SE' ||
        cart.codEmpresa != company ||
        cart.codOrigem != document) {
      return;
    }
    _resyncDebounce?.cancel();
    final revision = ++_stageRevision;
    _stageVerified = false;
    _safeNotifyListeners();
    await resyncVisibleDataSilently();
    if (!_disposed && (!_stageVerified || revision != _stageRevision)) {
      throw StateError('Releitura do picking pendente.');
    }
  }

  void _handleCartUpdate(ExpeditionCartRouteInternshipConsultationModel cartData) {
    if (_disposed || _cart == null) return;

    final oldSituation = _cart!.situacao.code;
    final newSituation = cartData.situacao.code;
    final statusChanged = oldSituation != newSituation;

    _stageRevision++;
    _stageVerified = false;
    _cart = cartData;
    _cartEventController.updateCurrentCart(cartData);

    if (statusChanged) _cartStatusChanged = true;
    if (statusChanged || editGuard != null) _safeNotifyListeners();

    // Debounce: em rajadas de eventos, só dispara o resync após um curto
    // período de silêncio. `resyncVisibleDataSilently` continua tratando
    // o adiamento quando há operações pendentes/carregando e o
    // re-enfileiramento.
    _resyncDebounce?.cancel();
    if (_socket?.isTrafficPaused == true) return;
    _resyncDebounce = Timer(_resyncDebounceDuration, () {
      if (_disposed) return;
      unawaited(resyncVisibleDataSilently());
    });
  }

  void _notifyOperationError(String itemId, String errorMessage) {
    if (!_errorController.isClosed) {
      _errorController.add(OperationError(itemId, errorMessage));
    }
  }

  SeparateItemConsultationModel? _findItemByItemId(String itemId) {
    for (final i in _items) {
      if (i.item == itemId) return i;
    }
    return null;
  }

  void _scheduleQueuedResyncIfReady() {
    if (_disposed || !_silentResyncQueued || hasPendingOperations || _isLoading) {
      return;
    }

    unawaited(resyncVisibleDataSilently());
  }

  void _applyLoadedItems(List<SeparateItemConsultationModel> items) {
    _itemsUnmodifiable = null;
    _items = PickingUtils.sortItemsByAddress(items, userSectorCode: _userModel?.codSetorEstoque);
    _stateManager.initial(_items);
    _nextItemCacheManager.update(_items, isItemCompleted);
    _safeNotifyListeners();
  }
}

class AddItemSeparationResult {
  final bool isSuccess;
  final String message;
  final double? addedQuantity;

  AddItemSeparationResult.success(this.message, {this.addedQuantity}) : isSuccess = true;

  AddItemSeparationResult.error(this.message) : isSuccess = false, addedQuantity = null;
}

class OperationError {
  final String itemId;
  final String message;

  OperationError(this.itemId, this.message);
}
