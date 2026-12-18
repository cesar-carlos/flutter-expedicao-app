import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/core/services/barcode_broadcast_service.dart';
import 'package:data7_expedicao/core/services/barcode_scanner_service.dart';
import 'package:data7_expedicao/core/services/scanner_mode_coordinator.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/scanner_preferences_controller.dart';

class BarcodeScanner extends StatefulWidget {
  final Function(String) onBarcodeScanned;
  final bool isLoading;
  final bool Function() Function() beginScan;

  const BarcodeScanner({super.key, required this.onBarcodeScanned, required this.beginScan, this.isLoading = false});

  @override
  State<BarcodeScanner> createState() => _BarcodeScannerState();
}

class _BarcodeScannerState extends State<BarcodeScanner> {
  final _barcodeController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _keyboardEnabled = false;
  final BarcodeScannerService _scannerService = locator<BarcodeScannerService>();
  final ScannerPreferencesController _preferencesController = ScannerPreferencesController();

  late final ScannerModeCoordinator _coordinator;

  @override
  void initState() {
    super.initState();

    _coordinator = ScannerModeCoordinator(
      broadcastService: locator<BarcodeBroadcastService>(),
      onBarcode: _onBroadcastCode,
    );

    _barcodeController.addListener(_onScannerInput);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        _preferencesController
            .loadModePreferences()
            .then(_coordinator.start)
            .then((_) {
              if (!mounted) return;
              if (!_coordinator.isBroadcastActive) {
                _focusNode.requestFocus();
              }
            })
            .catchError((Object e, StackTrace s) {
              AppLogger.warning(
                'Falha ao iniciar ScannerModeCoordinator (add cart)',
                tag: 'BarcodeScanner',
                error: e,
                stackTrace: s,
              );
            }),
      );
    });
  }

  void _onBroadcastCode(String code) {
    if (!mounted || widget.isLoading) return;
    final trimmed = _scannerService.cleanBarcodeText(code);
    if (trimmed.isEmpty) return;
    widget.onBarcodeScanned(trimmed);
  }

  bool Function()? _inputAllowed;

  void _onScannerInput() {
    if (_barcodeController.text.isEmpty) {
      _inputAllowed = null;
      return;
    }
    // Um leitor sem Enter pode entregar o mesmo código em várias parcelas.
    final allowed = _inputAllowed ??= widget.beginScan();
    if (!allowed()) {
      _barcodeController.clear();
      return;
    }
    if (_coordinator.isBroadcastActive || _keyboardEnabled) return;
    final input = _barcodeController.text;
    void complete() {
      if (!mounted || _keyboardEnabled || !identical(_inputAllowed, allowed) || _barcodeController.text != input) {
        return;
      }
      if (!allowed()) {
        _barcodeController.clear();
        return;
      }
      _processBarcode(input.trim());
    }

    _scannerService.processBarcodeInputWithControlDetection(input, (_) => complete(), complete);
  }

  void _processBarcode(String text) {
    if (text.isEmpty || widget.isLoading) return;

    final cleanText = _scannerService.cleanBarcodeText(text);

    if (_scannerService.isValidBarcodeLength(cleanText, isKeyboardInput: _keyboardEnabled)) {
      widget.onBarcodeScanned(cleanText);

      _barcodeController.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  Future<void> _toggleKeyboard() async {
    if (!mounted) return;
    setState(() {
      _keyboardEnabled = !_keyboardEnabled;
    });
    // Override manual: teclado ligado => para broadcast; desligado => religa.
    await _coordinator.setManualOverride(_keyboardEnabled);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    });
  }

  @override
  void dispose() {
    _barcodeController.removeListener(_onScannerInput);
    _barcodeController.dispose();
    _focusNode.dispose();
    unawaited(
      _coordinator.dispose().catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Erro ao encerrar ScannerModeCoordinator (add cart)',
          tag: 'BarcodeScanner',
          error: e,
          stackTrace: s,
        );
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.3),
            colorScheme.secondaryContainer.withValues(alpha: 0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3), width: 1),
      ),
      child: Column(
        children: [
          Icon(Icons.qr_code_scanner, size: 48, color: colorScheme.primary),

          const SizedBox(height: 12),

          Text(
            'Escaneie o Código de Barras',
            style: textTheme.titleLarge?.copyWith(color: colorScheme.onSurface, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 6),

          Text(
            _keyboardEnabled
                ? 'Digite o código de barras e pressione Enter'
                : 'Posicione o leitor sobre o código de barras do carrinho',
            style: textTheme.bodySmall?.copyWith(color: colorScheme.onSurface.withValues(alpha: 0.7)),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 16),

          TextFormField(
            controller: _barcodeController,
            focusNode: _focusNode,
            enabled: !widget.isLoading,
            autofocus: true,
            textInputAction: TextInputAction.done,
            keyboardType: _keyboardEnabled ? TextInputType.numberWithOptions(decimal: false) : TextInputType.none,
            inputFormatters: _keyboardEnabled ? [FilteringTextInputFormatter.digitsOnly] : null,
            enableInteractiveSelection: _keyboardEnabled,
            showCursor: true,
            decoration: InputDecoration(
              labelText: 'Código de Barras',
              hintText: _keyboardEnabled ? 'Digite o código...' : 'Aguardando scanner',
              prefixIcon: IconButton(
                icon: Icon(_keyboardEnabled ? Icons.keyboard : Icons.qr_code_scanner, color: colorScheme.primary),
                onPressed: () {
                  unawaited(
                    _toggleKeyboard().catchError((Object e, StackTrace s) {
                      AppLogger.warning(
                        'Falha ao alternar teclado/scanner (add cart)',
                        tag: 'BarcodeScanner',
                        error: e,
                        stackTrace: s,
                      );
                    }),
                  );
                },
                tooltip: _keyboardEnabled ? 'Usar scanner' : 'Usar teclado',
              ),
              suffixIcon: widget.isLoading
                  ? Container(
                      width: 20,
                      height: 20,
                      margin: const EdgeInsets.all(12),
                      child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.primary),
                    )
                  : ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _barcodeController,
                      builder: (context, value, child) {
                        final hasText = value.text.trim().isNotEmpty;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.clear, color: colorScheme.onSurfaceVariant),
                              onPressed: () {
                                _barcodeController.clear();
                                _focusNode.requestFocus();
                              },
                            ),
                            IconButton(
                              onPressed: hasText ? () => _onScanPressed() : null,
                              icon: const Icon(Icons.search),
                              tooltip: 'Buscar carrinho',
                            ),
                          ],
                        );
                      },
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colorScheme.primary, width: 2),
              ),
            ),
            onFieldSubmitted: (value) => _onScanPressed(),
          ),

          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: widget.isLoading ? null : _onScanPressed,
              icon: widget.isLoading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.onPrimary),
                    )
                  : const Icon(Icons.search, size: 18),
              label: Text(widget.isLoading ? 'Buscando...' : 'Buscar Carrinho'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onScanPressed() {
    if (_inputAllowed?.call() != true) {
      _barcodeController.clear();
      return;
    }
    final text = _barcodeController.text.trim();
    _processBarcode(text);
  }
}
