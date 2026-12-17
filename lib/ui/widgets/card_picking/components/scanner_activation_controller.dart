import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/keyboard_toggle_controller.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_scan_state.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/scanner_preferences_controller.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/scanner_broadcast_controller.dart';

class ScannerActivationController {
  final ScannerPreferencesController _preferencesController;
  final ScannerBroadcastController _broadcastController;

  bool _isInitialized = false;
  bool _isPaused = true;
  int _revision = 0;

  bool get isInitialized => _isInitialized;
  bool get isPaused => _isPaused;

  ScannerActivationController({
    ScannerPreferencesController? preferencesController,
    ScannerBroadcastController? broadcastController,
  }) : _preferencesController = preferencesController ?? ScannerPreferencesController(),
       _broadcastController = broadcastController ?? ScannerBroadcastController();

  void suspend() {
    _revision++;
    _isPaused = true;
    _isInitialized = false;
  }

  Future<void> pause({
    required PickingScanState scanState,
    required FocusNode scanFocusNode,
    required bool Function() mounted,
  }) async {
    if (!mounted()) return;
    suspend();
    scanState.setEnabled(false);
    scanFocusNode.unfocus();
    await _broadcastController.stop();
  }

  /// Uma pausa posterior invalida a tentativa, inclusive se a tela já voltou.
  Future<bool> reactivate({
    required PickingScanState scanState,
    required KeyboardToggleController keyboardController,
    required FocusNode scanFocusNode,
    required TextEditingController scanController,
    required void Function(String) onBarcodeScanned,
    required bool Function() canResume,
  }) async {
    final revision = ++_revision;
    bool current() => revision == _revision && canResume();
    if (!current()) return false;
    _isPaused = true;
    _isInitialized = false;
    await Future<void>.delayed(UIConstants.mediumDelay);
    if (!current()) return false;
    final preferences = await _preferencesController.loadModePreferences();
    if (!current()) return false;

    final useBroadcast = preferences.isBroadcastConfigured && !scanState.keyboardEnabled;
    if (useBroadcast) {
      await Future<void>.delayed(UIConstants.scannerBroadcastRecreateDelay);
      if (!current()) return false;
      await _broadcastController.start(
        action: preferences.action,
        extraKey: preferences.extraKey,
        onBarcodeReceived: (code) {
          if (!_isPaused && !scanState.keyboardEnabled && current()) onBarcodeScanned(code);
        },
      );
      if (!current()) return false;
      if (!_broadcastController.isActive) throw StateError('Scanner sem assinatura de broadcast.');
    } else if (preferences.isBroadcastConfigured) {
      await _broadcastController.stop();
      if (!current()) return false;
    } else {
      scanState.setKeyboardEnabled(false);
    }

    scanController.clear();
    scanState.setEnabled(true);
    await WidgetsBinding.instance.endOfFrame;
    if (!current()) return false;
    if (useBroadcast) {
      if (!_broadcastController.isActive) throw StateError('O scanner perdeu a assinatura de broadcast.');
    } else {
      if (!scanFocusNode.canRequestFocus) throw StateError('O campo do scanner não pode receber foco.');
      if (scanState.keyboardEnabled) {
        keyboardController.enableKeyboardMode();
      } else {
        keyboardController.enableScannerMode();
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!current()) return false;
      if (!scanState.keyboardEnabled && !scanFocusNode.hasFocus) throw StateError('O scanner não recebeu foco.');
    }
    _isInitialized = true;
    _isPaused = false;
    return true;
  }

  void dispose() {
    suspend();
    _broadcastController.dispose();
  }
}
