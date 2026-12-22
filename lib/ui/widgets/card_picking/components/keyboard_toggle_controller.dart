import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class KeyboardToggleController {
  final FocusNode scanFocusNode;
  final BuildContext context;

  static const Duration _focusDelay = UIConstants.shortDelay;
  static const Duration _keyboardDelay = UIConstants.shortLoadingDelay;
  static const Duration _initialFocusDelay = UIConstants.slideInDuration;

  final bool Function()? canFocus;
  int _revision = 0;
  KeyboardToggleController({required this.scanFocusNode, required this.context, this.canFocus});

  void cancelPendingFocus() => _revision++;

  bool _allowed(int revision) =>
      revision == _revision &&
      DialogRoutes.canScan(context) &&
      scanFocusNode.canRequestFocus &&
      (canFocus?.call() ?? true);

  void enableKeyboardMode() {
    final revision = ++_revision;
    scanFocusNode.unfocus();

    unawaited(
      Future<void>.delayed(_focusDelay, () {
        if (_allowed(revision)) {
          scanFocusNode.requestFocus();
          _forceKeyboardShow(revision);
        }
      }).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha no delayed de foco (teclado)',
          tag: 'KeyboardToggleController',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void enableScannerMode() {
    final revision = ++_revision;
    if (!_allowed(revision)) return;
    _hideKeyboard();
    scanFocusNode.requestFocus();
  }

  void setShelfMode({required bool manual, required bool broadcast}) {
    if (manual) {
      enableKeyboardMode();
      return;
    }
    final revision = ++_revision;
    if (!_allowed(revision)) return;
    _hideKeyboard();
    if (broadcast) {
      scanFocusNode.unfocus();
      return;
    }
    unawaited(
      Future<void>.delayed(_focusDelay, () {
        if (_allowed(revision)) scanFocusNode.requestFocus();
      }),
    );
  }

  void _forceKeyboardShow(int revision) {
    unawaited(
      Future<void>.delayed(_keyboardDelay, () async {
        if (!_allowed(revision)) return;
        try {
          await SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        } catch (error, stack) {
          AppLogger.warning(
            'Falha ao exibir teclado',
            tag: 'KeyboardToggleController',
            error: error,
            stackTrace: stack,
          );
          await Future<void>.delayed(_focusDelay);
          if (_allowed(revision)) scanFocusNode.requestFocus();
        }
      }),
    );
  }

  void _hideKeyboard() {
    final revision = _revision;
    unawaited(
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide').catchError((Object error, StackTrace stack) {
        AppLogger.warning('Falha ao ocultar teclado', tag: 'KeyboardToggleController', error: error, stackTrace: stack);
        if (context.mounted && _allowed(revision)) scanFocusNode.unfocus();
      }),
    );
  }

  void requestInitialFocus() {
    final revision = ++_revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_allowed(revision)) return;

      scanFocusNode.requestFocus();

      unawaited(
        Future<void>.delayed(_initialFocusDelay, () {
          if (_allowed(revision)) {
            scanFocusNode.requestFocus();
          }
        }).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha no delayed de foco inicial',
            tag: 'KeyboardToggleController',
            error: e,
            stackTrace: s,
          );
        }),
      );
    });
  }

  void returnFocusToScanner() {
    final revision = ++_revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_allowed(revision)) {
        scanFocusNode.requestFocus();
      }
    });
  }

  void forceFocusAndCloseKeyboard() => restoreInputFocus(keyboardEnabled: false);

  void restoreInputFocus({required bool keyboardEnabled}) {
    final revision = ++_revision;
    // O TextField precisa reconstruir depois de sair do processamento.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_allowed(revision)) {
        return;
      }
      scanFocusNode.requestFocus();
      FocusManager.instance.applyFocusChangesIfNeeded();
      if (!keyboardEnabled) _hideKeyboard();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
