import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/utils/picking_utils.dart';
import 'package:data7_expedicao/core/validation/common/socket_validation_helper.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_failure.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/keyboard_toggle_controller.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_dialog_manager.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/shelf_scanning_modal_v2.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class PickingFlowController {
  final CardPickingViewModel viewModel;
  final PickingDialogManager dialogManager;
  final AudioService audioService;
  final KeyboardToggleController keyboardController;

  bool _isFinishing = false;
  bool get isFinishing => _isFinishing;
  bool _hasShownSaveCartAfterSectorCompletion = false;
  final _loading = DialogHandle();
  final Future<void> Function()? onFinishPicking;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    // A espera pertence à página. O corpo pode ser substituído durante o envio.
    if (!_isFinishing) _loading.dispose();
  }

  PickingFlowController({
    required this.viewModel,
    required this.dialogManager,
    required this.audioService,
    required this.keyboardController,
    this.onFinishPicking,
  });

  Future<void> showShelfScanDialog(
    BuildContext context,
    SeparateItemConsultationModel nextItem, {
    VoidCallback? onShelfScanCompleted,
  }) {
    return DialogRoutes.show<void>(
          context: context,
          barrierDismissible: false,
          builder: (context) => ShelfScanningModalV2(
            expectedItem: nextItem.item,
            expectedAddress: nextItem.endereco!,
            expectedAddressDescription: nextItem.enderecoDescricao ?? 'Endereço não definido',
            viewModel: viewModel,
            onBack: () => DialogRoutes.close(context),
          ),
        )
        .whenComplete(() {
          if (!_disposed && context.mounted) onShelfScanCompleted?.call();
        })
        .catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha ao exibir modal de endereço ou ao retomar scanner',
            tag: 'PickingFlowController',
            error: e,
            stackTrace: s,
          );
        });
  }

  int? _completedSector() {
    final sector = PickingUtils.assignedSector(viewModel.userModel?.codSetorEstoque);
    if (sector == null || !viewModel.isCartInSeparationStatus || viewModel.isLoading || viewModel.hasError) return null;
    final items = viewModel.items.where((item) => PickingUtils.allowsSector(sector, item.codSetorEstoque));
    return items.isNotEmpty && items.every((item) => viewModel.isItemCompleted(item.item)) ? sector : null;
  }

  Future<void> checkAndShowSaveCartModal() async {
    final sector = _completedSector();
    if (sector == null) {
      _hasShownSaveCartAfterSectorCompletion = false;
      return;
    }
    if (_hasShownSaveCartAfterSectorCompletion || _disposed || _isFinishing) return;
    _hasShownSaveCartAfterSectorCompletion = true;
    final operator = viewModel.userModel?.codUsuario;
    bool valid() {
      final current =
          !_disposed && !_isFinishing && viewModel.userModel?.codUsuario == operator && _completedSector() == sector;
      if (!current) _hasShownSaveCartAfterSectorCompletion = false;
      return current;
    }

    await audioService.playAlertComplete();
    if (!valid()) return;
    dialogManager.showSaveCartAfterSectorCompletedDialog(
      sector,
      onFinishPicking ?? finishPicking,
      keyboardController.forceFocusAndCloseKeyboard,
      changes: viewModel,
      valid: valid,
    );
  }

  Future<void> finishPicking() async {
    if (_isFinishing || _disposed) return;

    final source = dialogManager.context;
    if (!source.mounted) return;
    // A recarga pode substituir o corpo enquanto o servidor confirma a gravação.
    final navigator = Scaffold.maybeOf(source)?.context ?? source;
    if (!DialogRoutes.current(navigator)) return;

    AppLogger.info('Iniciando finalização do picking', tag: 'PickingFlowController');

    final socketValidation = SocketValidationHelper.validateSocketState();
    if (!socketValidation.isValid) {
      AppLogger.warning(
        'Socket inválido ao salvar carrinho: ${socketValidation.errorMessage}',
        tag: 'PickingFlowController',
      );
      if (navigator.mounted) {
        await _showErrorDialog(
          navigator,
          'Conexão não está pronta. Verifique o indicador de conexão e tente novamente.',
        );
      }
      return;
    }

    AppLogger.progress('Socket validado com sucesso', tag: 'PickingFlowController');

    _isFinishing = true;

    bool savedSuccessfully = false;
    try {
      _showLoadingDialog(navigator);
      await WidgetsBinding.instance.endOfFrame;
      if (_disposed || !navigator.mounted) return;
      final result = await viewModel.saveCart(
        confirm: (physical, shortages) async {
          _loading.close();
          if (_disposed || !navigator.mounted) return false;
          final confirmed = await _showFinishConfirmationDialog(navigator, physical, shortages);
          if (!confirmed || _disposed || !navigator.mounted || !DialogRoutes.current(navigator)) return false;
          _showLoadingDialog(navigator);
          await WidgetsBinding.instance.endOfFrame;
          return !_disposed && navigator.mounted && _loading.isShowing;
        },
      );
      _loading.close();
      if (!navigator.mounted) return;
      Future<void>? feedback;
      result.fold(
        (_) {
          savedSuccessfully = true;
          viewModel.stopCartEventMonitoring();
          unawaited(
            Future<void>.sync(audioService.playSuccess).catchError((Object e, StackTrace s) {
              AppLogger.warning(
                'Falha ao reproduzir som de sucesso',
                tag: 'PickingFlowController',
                error: e,
                stackTrace: s,
              );
            }),
          );
          AppLogger.success('Carrinho salvo com sucesso', tag: 'PickingFlowController');
          AppLogger.info('Retornando para tela anterior', tag: 'PickingFlowController');
        },
        (failure) {
          if (failure is AppFailure && failure.code == 'SAVE_CANCELLED') return;
          final message = AppFailure.forUser(failure, fallback: 'Confira o estado do carrinho antes de prosseguir.');
          final details = failure is SaveSeparationCartFailure ? failure.details : null;
          feedback = _showErrorDialog(navigator, message, details: details);
        },
      );
      if (!savedSuccessfully) {
        await feedback;
        return;
      }
      // O host apresenta avisos e encerramento da sessão ao final do quadro.
      await WidgetsBinding.instance.endOfFrame;
      if (!navigator.mounted) return;
      if (await DialogRoutes.ready(navigator) && navigator.mounted && DialogRoutes.current(navigator)) {
        GoRouter.of(navigator).pop('save_cart');
      }
    } on TimeoutException catch (e) {
      AppLogger.error('TimeoutException ao salvar carrinho', tag: 'PickingFlowController', error: e);
      if (navigator.mounted) await _handleTimeoutError(navigator);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro inesperado ao salvar carrinho',
        tag: 'PickingFlowController',
        error: e,
        stackTrace: stackTrace,
      );
      _loading.close();
      if (navigator.mounted && !savedSuccessfully) {
        await _showErrorDialog(navigator, AppFailure.forUser(e, fallback: 'Erro ao salvar carrinho. Tente novamente.'));
      }
    } finally {
      _loading.close();
      if (!savedSuccessfully) {
        _isFinishing = false;
        if (navigator.mounted) viewModel.startCartEventMonitoring();
      }
    }
  }

  void _showLoadingDialog(BuildContext context) {
    unawaited(
      _loading.show(
        context,
        (_) => const AlertDialog(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: UIConstants.defaultPadding),
              Text('Salvando carrinho...'),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleTimeoutError(BuildContext navigator) async {
    unawaited(
      Future<void>.sync(audioService.playError).catchError((Object err, StackTrace s) {
        AppLogger.warning(
          'Falha ao reproduzir som de erro (timeout)',
          tag: 'PickingFlowController',
          error: err,
          stackTrace: s,
        );
      }),
    );

    if (!navigator.mounted) {
      AppLogger.warning('Navigator desmontado ao tratar timeout', tag: 'PickingFlowController');
      return;
    }

    _loading.close();
    await _showErrorDialog(
      navigator,
      'Reabra o carrinho e confira o resultado antes de prosseguir.',
      details: 'Tempo de resposta esgotado.',
    );
  }

  Future<void> _showErrorDialog(BuildContext context, String message, {String? details}) {
    return DialogRoutes.show<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Erro'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (details != null) ...[
              SizedBox(height: UIConstants.smallPadding),
              Text(
                details,
                style: AppFonts.inter(
                  fontSize: UIConstants.smallFontSize,
                  color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        actions: [TextButton(onPressed: () => DialogRoutes.close(dialogContext), child: const Text('Fechar'))],
      ),
    ).catchError((Object e, StackTrace s) {
      AppLogger.warning('Falha ao exibir dialog de erro', tag: 'PickingFlowController', error: e, stackTrace: s);
    });
  }

  Future<bool> _showFinishConfirmationDialog(BuildContext context, int physical, int shortages) async {
    final cart = viewModel.cart;
    if (cart == null) return false;

    final completedItems = viewModel.completedItems;
    final totalItems = viewModel.totalItems;
    final progress = viewModel.progress;

    int pendingOps = 0;
    for (final item in viewModel.items) {
      final itemState = viewModel.pickingState.getItemState(item.item);
      if (itemState?.hasPendingSync == true) {
        pendingOps += itemState!.pendingOperations.length;
      }
    }

    final result =
        await DialogRoutes.show<bool>(
          context: context,
          changes: viewModel,
          valid: () => !_disposed && !viewModel.hasError && !viewModel.isLoading && viewModel.isCartInSeparationStatus,
          builder: (dialogContext) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.check_circle, color: AppColors.success, size: UIConstants.mediumIconSize),
                SizedBox(width: UIConstants.smallPadding),
                const Expanded(child: Text('Finalizar Separação', overflow: TextOverflow.ellipsis)),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Confirma finalização do carrinho ${cart.nomeCarrinho}?'),
                    SizedBox(height: UIConstants.defaultPadding),
                    _buildInfoRow('Código', '#${cart.codCarrinho}'),
                    _buildInfoRow('Leituras físicas', '$physical'),
                    _buildInfoRow('Marcas de falta', '$shortages'),
                    _buildInfoRow('Itens totais', '$totalItems'),
                    _buildInfoRow('Itens separados', '$completedItems'),
                    _buildInfoRow('Progresso', '${(progress * 100).toInt()}%'),
                    if (pendingOps > 0) ...[
                      SizedBox(height: UIConstants.smallFontSize),
                      Container(
                        padding: const EdgeInsets.all(UIConstants.smallPadding),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning, color: AppColors.warning, size: UIConstants.smallIconSize),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Há $pendingOps operação${pendingOps == 1 ? '' : 'es'} sincronizando',
                                style: AppFonts.inter(fontSize: UIConstants.tinyFontSize, color: AppColors.warning),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => DialogRoutes.close(dialogContext, false), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: pendingOps == 0 ? () => DialogRoutes.close(dialogContext, true) : null,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: AppColors.white),
                child: const Text('Confirmar Finalização'),
              ),
            ],
          ),
        ).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha ao exibir confirmação de finalização (picking)',
            tag: 'PickingFlowController',
            error: e,
            stackTrace: s,
          );
          return false;
        });

    return result ?? false;
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: AppFonts.inter(fontWeight: FontWeight.bold, fontSize: UIConstants.smallFontSize),
            ),
          ),
          Expanded(
            child: Text(value, style: AppFonts.inter(fontSize: UIConstants.smallFontSize)),
          ),
        ],
      ),
    );
  }
}
