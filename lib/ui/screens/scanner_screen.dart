import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/presentation/viewmodels/scanner_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/scanner_title_with_connection_status.dart';
import 'package:data7_expedicao/core/services/barcode_broadcast_service.dart';
import 'package:data7_expedicao/core/services/scanner_mode_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/config_viewmodel.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';
import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/localization/localization_extensions.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final FocusNode _focusNode = FocusNode();
  final ConfigViewModel _configViewModel = locator<ConfigViewModel>();
  late final ScannerModeCoordinator _coordinator;

  @override
  void initState() {
    super.initState();

    _coordinator = ScannerModeCoordinator(
      broadcastService: locator<BarcodeBroadcastService>(),
      onBarcode: _onBroadcastCode,
    );

    // Listener para mudanças de foco. Item 9: guardamos a referência do
    // listener para poder removê-lo no dispose antes de descartar o node.
    _focusNode.addListener(_onFocusChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        _startScannerCoordinator().catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha ao iniciar ScannerModeCoordinator',
            tag: 'ScannerScreen',
            error: e,
            stackTrace: s,
          );
        }),
      );
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {}); // atualiza o indicador visual
  }

  Future<void> _startScannerCoordinator() async {
    await _coordinator.start(_loadScannerPreferences());
    if (!mounted) return;
    if (!_coordinator.isBroadcastActive) {
      _focusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    unawaited(
      _coordinator.dispose().catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Erro ao encerrar ScannerModeCoordinator (tela scanner)',
          tag: 'ScannerScreen',
          error: e,
          stackTrace: s,
        );
      }),
    );
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onBroadcastCode(String code) {
    if (!mounted) return;
    final vm = context.read<ScannerViewModel>();
    vm.addFullCode(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(
        title: const ScannerTitleWithConnectionStatus(),
        showSocketStatus: false,
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back),
          tooltip: context.l10n.back,
        ),
      ),
      body: Consumer<ScannerViewModel>(
        builder: (context, scannerViewModel, child) {
          return KeyboardListener(
            autofocus: true,
            focusNode: _focusNode,
            onKeyEvent: (KeyEvent event) {
              if (_coordinator.isBroadcastActive) return;
              if (event is KeyDownEvent) {
                // Se for Enter, processar imediatamente
                if (event.logicalKey == LogicalKeyboardKey.enter) {
                  scannerViewModel.processScannedCode();
                  return; // Não processar caracteres após Enter
                }

                // Para outros caracteres, apenas adicionar (debounce será processado pelo timer)
                if (event.character != null && event.character!.isNotEmpty) {
                  scannerViewModel.addCharacter(event.character!);
                  // Não processar debounce aqui - deixar o serviço gerenciar
                }
              }
            },
            child: Column(
              children: [
                // Barra de ações do scanner
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Leituras: ${scannerViewModel.scanHistory.length}',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _focusNode.hasFocus ? AppColors.success : AppColors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _focusNode.hasFocus ? 'Scanner ativo' : 'Scanner inativo',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: _focusNode.hasFocus ? AppColors.success : AppColors.grey,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (scannerViewModel.scanHistory.isNotEmpty)
                            ElevatedButton.icon(
                              icon: const Icon(Icons.clear_all, size: 18),
                              label: const Text('Limpar Tudo'),
                              onPressed: () => _showClearAllDialog(context, scannerViewModel),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).colorScheme.error,
                                foregroundColor: Theme.of(context).colorScheme.onError,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                            ),
                          if (scannerViewModel.scannedCode.isNotEmpty)
                            ElevatedButton.icon(
                              icon: const Icon(Icons.clear, size: 18),
                              label: const Text('Limpar Atual'),
                              onPressed: scannerViewModel.clearCurrentCode,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Área de exibição do código atual
                if (scannerViewModel.scannedCode.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).colorScheme.primary, width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.lastReadingColon,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          scannerViewModel.scannedCode,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                // Lista de leituras
                Expanded(child: _buildScanList(scannerViewModel)),
              ],
            ),
          );
        },
      ),
    );
  }

  ScannerModePreferences _loadScannerPreferences() {
    try {
      _configViewModel.loadConfigSilent();
      final cfg = _configViewModel.currentConfig;
      return ScannerModePreferences(
        mode: cfg.scannerInputMode,
        action: (cfg.broadcastAction ?? '').trim(),
        extraKey: (cfg.broadcastExtraKey ?? '').trim(),
      );
    } catch (_) {
      return ScannerModePreferences.empty;
    }
  }

  /// Constrói a lista de leituras
  Widget _buildScanList(ScannerViewModel viewModel) {
    if (viewModel.scanHistory.isEmpty) {
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;

      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.qr_code_scanner_outlined, size: 64, color: colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              'Nenhuma leitura registrada',
              style: theme.textTheme.titleLarge?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              'Use o scanner para adicionar códigos',
              style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: viewModel.scanHistory.length,
      itemBuilder: (context, index) {
        final scan = viewModel.scanHistory[index];
        final isLatest = index == 0;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: isLatest ? 4 : 1,
          color: isLatest ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3) : null,
          child: ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isLatest ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.secondary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: AppFonts.inter(
                    color: isLatest
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSecondary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            title: Text(
              scan.code,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isLatest ? Theme.of(context).colorScheme.primary : null,
              ),
            ),
            subtitle: Text(
              _formatTimestamp(scan.timestamp),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLatest)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'ÚLTIMO',
                      style: AppFonts.inter(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontSize: UIConstants.extraSmallFontSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                  onPressed: () => _showDeleteDialog(context, viewModel, index),
                  tooltip: 'Remover leitura',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Formata timestamp para exibição
  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Agora mesmo';
    } else if (difference.inMinutes < 60) {
      return 'Há ${difference.inMinutes} min';
    } else if (difference.inHours < 24) {
      return 'Há ${difference.inHours}h';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year} '
          '${timestamp.hour.toString().padLeft(2, '0')}:'
          '${timestamp.minute.toString().padLeft(2, '0')}';
    }
  }

  /// Mostra diálogo de confirmação para deletar uma leitura
  void _showDeleteDialog(BuildContext context, ScannerViewModel viewModel, int index) {
    final scan = viewModel.scanHistory[index];

    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Remover Leitura'),
          content: Text('Deseja remover a leitura "${scan.code}"?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
            TextButton(
              onPressed: () {
                viewModel.removeFromHistory(index);
                Navigator.of(dialogContext).pop();
              },
              style: TextButton.styleFrom(foregroundColor: Theme.of(dialogContext).colorScheme.error),
              child: const Text('Remover'),
            ),
          ],
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog de remover leitura',
          tag: 'ScannerScreen',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  /// Mostra diálogo de confirmação para limpar todas as leituras
  void _showClearAllDialog(BuildContext context, ScannerViewModel viewModel) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Limpar Todas as Leituras'),
          content: Text('Deseja remover todas as ${viewModel.scanHistory.length} leituras?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
            TextButton(
              onPressed: () {
                viewModel.clearHistory();
                Navigator.of(dialogContext).pop();
              },
              style: TextButton.styleFrom(foregroundColor: Theme.of(dialogContext).colorScheme.error),
              child: const Text('Limpar Tudo'),
            ),
          ],
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog de limpar leituras',
          tag: 'ScannerScreen',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }
}
