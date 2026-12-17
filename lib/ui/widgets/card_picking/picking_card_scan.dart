import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/index.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/scan_ui_controller.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class PickingCardScan extends StatefulWidget {
  final ExpeditionCartRouteInternshipConsultationModel cart;
  final CardPickingViewModel viewModel;

  const PickingCardScan({super.key, required this.cart, required this.viewModel});

  @override
  State<PickingCardScan> createState() => _PickingCardScanState();
}

class _PickingCardScanProvider extends StatelessWidget {
  final PickingScanState scanState;
  final ExpeditionCartRouteInternshipConsultationModel cart;
  final CardPickingViewModel viewModel;
  final TextEditingController quantityController;
  final FocusNode quantityFocusNode;
  final TextEditingController scanController;
  final FocusNode scanFocusNode;
  final VoidCallback onToggleKeyboard;
  final void Function(String) onBarcodeScanned;

  const _PickingCardScanProvider({
    required this.scanState,
    required this.cart,
    required this.viewModel,
    required this.quantityController,
    required this.quantityFocusNode,
    required this.scanController,
    required this.scanFocusNode,
    required this.onToggleKeyboard,
    required this.onBarcodeScanned,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PickingScanState>.value(
      value: scanState,
      child: PickingScreenLayout(
        cart: cart,
        viewModel: viewModel,
        quantityController: quantityController,
        quantityFocusNode: quantityFocusNode,
        scanController: scanController,
        scanFocusNode: scanFocusNode,
        onToggleKeyboard: onToggleKeyboard,
        onBarcodeScanned: onBarcodeScanned,
      ),
    );
  }
}

class _PickingCardScanState extends State<PickingCardScan> with AutomaticKeepAliveClientMixin {
  static const String _defaultQuantity = '1';

  final _scanController = TextEditingController();

  final _quantityController = TextEditingController(text: _defaultQuantity);

  final _scanFocusNode = FocusNode();
  final _quantityFocusNode = FocusNode();

  late final PickingScanState _scanState;

  late final KeyboardToggleController _keyboardController;
  late final ScanInputProcessor _scanProcessor;
  late final CartStatusCache _statusCache;
  late final PickingDialogManager _dialogManager;
  late final ScanUiController _scanUiController;
  late final PickingFlowController _flowController;
  late final ScannerPreferencesController _scannerPreferencesController;
  late final ScannerBroadcastController _scannerBroadcastController;
  late final ScannerActivationController _scannerActivationController;

  final AudioService _audioService = locator<AudioService>();

  StreamSubscription<OperationError>? _errorSubscription;

  Timer? _shelfScanTimer;
  Timer? _reactivationTimer;

  bool _hasShownInitialShelfScan = false;

  bool _resuming = false;
  bool _shelfOpen = false;
  bool? _visible;
  Timer? _retryScanner;

  /// Item 2/6: último valor conhecido de isCartInSeparationStatus, para
  /// reagir apenas quando a situação do carrinho muda (e não a cada build).
  bool? _lastCartInSeparationStatus;

  /// Item 5: enquanto o carrinho está sendo salvo/finalizado, scans
  /// concorrentes (foco e broadcast) são ignorados.
  bool _isSavingCart = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initializeComponents();
    _setupListeners();
    _scanState.setEnabled(false);

    _errorSubscription = widget.viewModel.operationErrors.listen(_handleOperationError);

    widget.viewModel.addListener(_onViewModelChanged);

    unawaited(
      Future<void>.delayed(UIConstants.longDelay, () {
        if (mounted && !_hasShownInitialShelfScan) {
          if (widget.viewModel.items.isNotEmpty && !widget.viewModel.isLoading) {
            _checkInitialShelfScan();
          }
        }
      }).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha no delayed de scan inicial de prateleira',
          tag: 'PickingCardScan',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _initializeComponents() {
    _scanState = PickingScanState();
    _keyboardController = KeyboardToggleController(
      scanFocusNode: _scanFocusNode,
      context: context,
      canFocus: () => _canResume && _scanState.enabled && !_scanState.isProcessingScan,
    );
    _scanProcessor = ScanInputProcessor(viewModel: widget.viewModel);
    _statusCache = CartStatusCache(viewModel: widget.viewModel);
    _dialogManager = PickingDialogManager(context: context, scanFocusNode: _scanFocusNode);
    _scannerPreferencesController = ScannerPreferencesController();
    _scannerBroadcastController = ScannerBroadcastController(
      onRestartFailed: () {
        if (!mounted || _shelfOpen || _scanState.keyboardEnabled || !_isBroadcastMode) return;
        _suspendScanner();
        if (_canResume) _offerScannerRetry();
      },
    );
    _scannerActivationController = ScannerActivationController(
      preferencesController: _scannerPreferencesController,
      broadcastController: _scannerBroadcastController,
    );
    _scanUiController = ScanUiController(
      dialogManager: _dialogManager,
      audioService: _audioService,
      quantityController: _quantityController,
      onFinishPicking: _finishPicking,
      onAddItem: _addItemToSeparation,
      context: context,
    );
    _flowController = PickingFlowController(
      onFinishPicking: _finishPicking,
      viewModel: widget.viewModel,
      dialogManager: _dialogManager,
      audioService: _audioService,
      keyboardController: _keyboardController,
    );
  }

  void _setupListeners() {
    _scanController.addListener(_onScannerInput);
  }

  bool get _isBroadcastMode => _scannerPreferencesController.isBroadcastConfigured;

  bool _isCartInSeparationStatus() {
    return _statusCache.isCartInSeparationStatus();
  }

  bool _shouldActivateScanner() {
    if (_isSavingCart || widget.viewModel.isSavingCart || widget.viewModel.isLoading) return false;
    if (widget.viewModel.isShortageScreenOpen) return false;
    return shouldActivatePickingScanner(
      isCartInSeparation: _isCartInSeparationStatus(),
      hasNextItem: widget.viewModel.nextItem != null,
    );
  }

  bool get _canResume =>
      mounted &&
      !_shelfOpen &&
      DialogRoutes.canScan(context) &&
      widget.viewModel.isCartInSeparationStatus &&
      _shouldActivateScanner();

  void _offerScannerRetry() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Não foi possível ativar o scanner.'),
        action: SnackBarAction(label: 'Tentar novamente', onPressed: () => unawaited(_resumeScanner())),
      ),
    );
  }

  void _suspendScanner() {
    _keyboardController.cancelPendingFocus();
    _retryScanner?.cancel();
    _scannerActivationController.suspend();
    _scanState.setEnabled(false);
  }

  void _invalidateCartStatusCache() {
    _statusCache.invalidateCache();
  }

  Future<void> _openShelf(SeparateItemConsultationModel nextItem) async {
    if (!mounted || _shelfOpen || !_shouldActivateScanner() || !widget.viewModel.isCartInSeparationStatus) return;
    _shelfOpen = true;
    try {
      await _scannerActivationController.pause(
        scanState: _scanState,
        scanFocusNode: _scanFocusNode,
        mounted: () => mounted,
      );
      if (mounted && !_isSavingCart) await _flowController.showShelfScanDialog(context, nextItem);
    } finally {
      _shelfOpen = false;
      if (mounted) unawaited(_resumeScanner());
    }
  }

  Future<void> _resumeScanner({bool retry = true}) async {
    if (!mounted ||
        _resuming ||
        _shelfOpen ||
        !_shouldActivateScanner() ||
        _scannerActivationController.isInitialized ||
        !DialogRoutes.current(context)) {
      return;
    }
    _resuming = true;
    _retryScanner?.cancel();
    var failed = false;
    try {
      if (!await DialogRoutes.ready(context) || !_canResume) return;
      if (!await widget.viewModel.verifyOperator() || !_canResume) return;
      await _scannerActivationController.reactivate(
        scanState: _scanState,
        keyboardController: _keyboardController,
        scanFocusNode: _scanFocusNode,
        scanController: _scanController,
        onBarcodeScanned: _onBarcodeScanned,
        canResume: () => _canResume,
      );
    } catch (error, stackTrace) {
      failed = true;
      AppLogger.warning('Falha ao retomar o scanner', tag: 'PickingCardScan', error: error, stackTrace: stackTrace);
    } finally {
      _resuming = false;
      if (mounted && _scannerActivationController.isPaused) {
        _scanState.setEnabled(false);
        if (_canResume) {
          if (failed && !retry) {
            _offerScannerRetry();
          } else {
            _retryScanner = Timer(
              UIConstants.scannerReactivationDelay,
              () => unawaited(_resumeScanner(retry: !failed)),
            );
          }
        }
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) == true;
    if (_visible == visible) return;
    _visible = visible;
    if (!visible) {
      _keyboardController.cancelPendingFocus();
      _scannerActivationController.suspend();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _visible != visible) return;
      if (visible) {
        unawaited(_resumeScanner());
      } else {
        _scanState.setEnabled(false);
      }
    });
  }

  void _onScannerInput() {
    if (_isBroadcastMode || _scannerActivationController.isPaused || !_canResume) return;
    if (_scanState.keyboardEnabled || _scanController.text.isEmpty) return;

    _processScannerInput();
  }

  void _processScannerInput() {
    final text = _scanController.text.trim();
    AppLogger.debug('Processing scanner input: $text', tag: 'PickingCardScan');
    _scanProcessor.processScannerInput(text, _handleCompleteBarcode, _waitForMoreInput);
  }

  void _handleCompleteBarcode(String barcode) {
    AppLogger.debug('Complete barcode scanned: $barcode', tag: 'PickingCardScan');
    _clearScannerFieldAfterDelay();
    _onBarcodeScanned(barcode);
  }

  void _waitForMoreInput() {
    if (!mounted || _scanController.text.isEmpty) return;

    final barcode = _scanController.text.trim();
    AppLogger.debug('Timeout/partial barcode: $barcode', tag: 'PickingCardScan');
    _clearScannerFieldAfterDelay();
    _onBarcodeScanned(barcode);
  }

  void _clearScannerFieldAfterDelay() {
    unawaited(
      Future<void>.delayed(UIConstants.scannerDisplayDelay, () {
        if (mounted) {
          _scanController.clear();
        }
      }).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao limpar campo do scanner após delay',
          tag: 'PickingCardScan',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _toggleKeyboard() {
    if (!_canResume || _scannerActivationController.isPaused || _scanState.isProcessingScan) return;
    _scanState.toggleKeyboard();
    if (_isBroadcastMode) {
      if (!_scanState.keyboardEnabled) {
        _suspendScanner();
        unawaited(_resumeScanner());
        return;
      }
      unawaited(_scannerBroadcastController.stop());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_canResume && !_scannerActivationController.isPaused) {
        if (_scanState.keyboardEnabled) {
          _keyboardController.enableKeyboardMode();
        } else {
          _keyboardController.enableScannerMode();
        }
      }
    });
  }

  void _handleOperationError(OperationError error) {
    if (!mounted) return;

    _audioService.playError();

    final item = widget.viewModel.items.cast<SeparateItemConsultationModel?>().firstWhere(
      (i) => i?.item == error.itemId,
      orElse: () => null,
    );

    if (item != null) {
      _dialogManager.showErrorDialog(
        item.codigoBarras ?? '',
        item.nomeProduto,
        'Erro ao sincronizar: ${error.message}',
      );
    }
  }

  @override
  void dispose() {
    _retryScanner?.cancel();
    _flowController.dispose();
    _shelfScanTimer?.cancel();
    _reactivationTimer?.cancel();
    _scannerActivationController.dispose();
    _errorSubscription?.cancel();
    widget.viewModel.removeListener(_onViewModelChanged);
    _scanController.removeListener(_onScannerInput);
    _scanController.dispose();
    _scanFocusNode.dispose();
    _quantityController.dispose();
    _quantityFocusNode.dispose();

    _statusCache.clear();
    _scanProcessor.dispose();
    _scanState.dispose();

    super.dispose();
  }

  void _onViewModelChanged() {
    if (!mounted) return;

    final isCartInSeparation = widget.viewModel.isCartInSeparationStatus;
    if (_lastCartInSeparationStatus != isCartInSeparation) {
      _lastCartInSeparationStatus = isCartInSeparation;
      _invalidateCartStatusCache();
    }

    if (!_shouldActivateScanner()) _suspendScanner();
    _shelfScanTimer?.cancel();
    _reactivationTimer?.cancel();

    if (!_shouldActivateScanner() || widget.viewModel.isLoading) {
      return;
    }

    _shelfScanTimer = Timer(UIConstants.shortLoadingDelay, () {
      if (mounted) _checkInitialShelfScan();
    });

    _reactivationTimer = Timer(UIConstants.scannerReactivationDelay, () => unawaited(_resumeScanner()));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // Item 2: o gating do scanner (setEnabled) NÃO é mais agendado a cada
    // build. A reação à mudança de isCartInSeparationStatus é feita em
    // _onViewModelChanged (listener do ViewModel), evitando enfileirar um
    // postFrameCallback por rebuild. O build agora apenas monta a árvore.
    return RepaintBoundary(
      child: _PickingCardScanProvider(
        scanState: _scanState,
        cart: widget.cart,
        viewModel: widget.viewModel,
        quantityController: _quantityController,
        quantityFocusNode: _quantityFocusNode,
        scanController: _scanController,
        scanFocusNode: _scanFocusNode,
        onToggleKeyboard: _toggleKeyboard,
        onBarcodeScanned: _onBarcodeScanned,
      ),
    );
  }

  Future<void> _onBarcodeScanned(String barcode) async {
    AppLogger.debug(
      'Barcode scanned: mode=${_scannerPreferencesController.mode} code="$barcode"',
      tag: 'PickingCardScan',
    );
    if (barcode.trim().isEmpty || !_canResume || _scannerActivationController.isPaused) return;

    if (widget.viewModel.isShortageScreenOpen || !_shouldActivateScanner()) {
      AppLogger.debug('Scan ignorado: scanner inativo neste estado do carrinho', tag: 'PickingCardScan');
      return;
    }

    // B2: aquisicao atomica do lock de processamento.
    // Em modo broadcast, multiplos Intents podem chegar antes do startProcessing,
    // causando dupla adicao no carrinho. tryStartProcessing garante que apenas
    // o primeiro scan concorrente avance.
    if (!_scanState.tryStartProcessing()) {
      AppLogger.debug('Scan ignored: another scan in progress', tag: 'PickingCardScan');
      return;
    }

    try {
      final nextItem = widget.viewModel.nextItem;

      if (nextItem != null && widget.viewModel.shouldScanShelf(nextItem)) {
        // Libera o lock antes de pausar para shelf, pois o fluxo dali
        // entra em outro caminho assincrono.
        _scanState.stopProcessing();
        await _openShelf(nextItem);
        return;
      }

      _scanController.clear();

      final num inputQuantity;
      try {
        final value = StockShortageQuantity.parse(_quantityController.text, localized: true);
        if (!value.isPositive) throw const StockShortageQuantityFailure();
        inputQuantity = value.numeric;
      } on StockShortageQuantityFailure {
        _dialogManager.showErrorDialog(
          barcode,
          'Quantidade inválida',
          'Informe uma quantidade positiva com até quatro casas decimais.',
        );
        return;
      }

      final scanResult = widget.viewModel.processScan(
        barcode: barcode,
        inputQuantity: inputQuantity,
        isCartInSeparation: _isCartInSeparationStatus(),
      );

      await _scanUiController.handleScanResult(barcode, scanResult, inputQuantity);
    } finally {
      _scanState.stopProcessing();
      if (mounted && _shouldActivateScanner() && !_isSavingCart && !_scannerActivationController.isPaused) {
        _keyboardController.restoreInputFocus(keyboardEnabled: _scanState.keyboardEnabled);
      }
    }
  }

  Future<bool> _addItemToSeparation(
    SeparateItemConsultationModel item,
    String barcode,
    num quantity,
    num originalQuantity,
  ) async {
    try {
      final result = await widget.viewModel.addScannedItem(itemId: item.item, quantity: quantity);

      if (result.isSuccess) {
        if (item.endereco != null) {
          widget.viewModel.updateScannedAddress(item.endereco!);
        }

        await _scanProcessor.handleSuccessfulItemAddition(
          item,
          quantity,
          _resetQuantityIfNeeded,
          _invalidateCartStatusCache,
          () async {},
        );

        unawaited(
          _checkNextItemShelfScanAsync()
              .then((_) async {
                if (!mounted) return;
                await Future.delayed(UIConstants.mediumDelay);
                if (mounted) await _checkAndShowSaveCartModal();
              })
              .catchError((Object e, StackTrace s) {
                AppLogger.warning(
                  'Falha na sequência pós-adicionar item (prateleira/salvar)',
                  tag: 'PickingCardScan',
                  error: e,
                  stackTrace: s,
                );
              }),
        );

        return true;
      } else {
        if (originalQuantity != quantity) {
          _quantityController.text = originalQuantity.toString();
        }
        _scanProcessor.handleFailedItemAddition(item, result.message);
        _dialogManager.showErrorDialog(barcode, item.nomeProduto, result.message);
        return false;
      }
    } catch (e, stackTrace) {
      if (originalQuantity != quantity) {
        _quantityController.text = originalQuantity.toString();
      }
      AppLogger.error('Erro inesperado ao processar scan', tag: 'PickingCardScan', error: e, stackTrace: stackTrace);
      final message = AppFailure.forUser(e, fallback: 'Não foi possível processar o item. Tente novamente.');
      _scanProcessor.handleFailedItemAddition(item, message);
      _dialogManager.showErrorDialog(barcode, item.nomeProduto, message);
      return false;
    }
  }

  void _checkInitialShelfScan() {
    if (!mounted || _hasShownInitialShelfScan) return;

    final nextItem = widget.viewModel.shouldShowInitialShelfScan();
    if (nextItem != null) {
      _hasShownInitialShelfScan = true;

      unawaited(
        Future<void>.delayed(UIConstants.shortLoadingDelay, () {
          if (mounted) {
            return _openShelf(nextItem);
          }
        }).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha no delayed antes do scan inicial de prateleira',
            tag: 'PickingCardScan',
            error: e,
            stackTrace: s,
          );
        }),
      );
    }
  }

  Future<void> _checkNextItemShelfScanAsync() async {
    await Future.delayed(UIConstants.shortLoadingDelay);
    if (!mounted) return;

    final nextItem = widget.viewModel.nextItem;

    if (nextItem != null && widget.viewModel.shouldScanShelf(nextItem)) {
      await _openShelf(nextItem);
    }
  }

  void _resetQuantityIfNeeded() {
    if (_quantityController.text != _defaultQuantity) _quantityController.text = _defaultQuantity;
  }

  Future<void> _checkAndShowSaveCartModal() => _flowController.checkAndShowSaveCartModal();

  Future<void> _finishPicking() async {
    if (!mounted || _isSavingCart || !DialogRoutes.current(context)) return;
    // Após sucesso, mantenha o scanner bloqueado até a saída da tela.
    _isSavingCart = true;
    _suspendScanner();
    try {
      await _flowController.finishPicking();
    } finally {
      _isSavingCart = _flowController.isFinishing;
      if (mounted && !_isSavingCart) {
        unawaited(_resumeScanner());
      }
    }
  }
}
