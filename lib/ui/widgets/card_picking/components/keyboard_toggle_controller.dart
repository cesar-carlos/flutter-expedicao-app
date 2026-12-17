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

  void _forceKeyboardShow(int revision) {
    unawaited(
      Future<void>.delayed(_keyboardDelay, () {
        if (_allowed(revision)) {
          try {
            SystemChannels.textInput.invokeMethod('TextInput.show');
          } catch (e) {
            unawaited(
              Future<void>.delayed(_focusDelay, () {
                if (_allowed(revision)) {
                  scanFocusNode.requestFocus();
                }
              }).catchError((Object err, StackTrace st) {
                AppLogger.warning(
                  'Falha no delayed de fallback de foco (teclado)',
                  tag: 'KeyboardToggleController',
                  error: err,
                  stackTrace: st,
                );
              }),
            );
          }
        }
      }).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir teclado (delayed)',
          tag: 'KeyboardToggleController',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _hideKeyboard() {
    try {
      SystemChannels.textInput.invokeMethod('TextInput.hide');
    } catch (e) {
      FocusScope.of(context).unfocus();
    }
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
