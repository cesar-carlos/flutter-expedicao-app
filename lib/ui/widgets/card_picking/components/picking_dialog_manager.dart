import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/picking_dialog.dart';

class PickingDialogManager {
  final BuildContext context;
  final FocusNode scanFocusNode;

  PickingDialogManager({required this.context, required this.scanFocusNode});

  void showErrorDialog(String barcode, String productName, String errorMessage) {
    _showDialogWithFocusReturn(
      () => PickingDialogs.addItemError(barcode: barcode, productName: productName, errorMessage: errorMessage),
    );
  }

  void showWrongProductDialog(String barcode, String expectedAddress, String expectedProduct, String expectedBarcode) {
    _showDialogWithFocusReturn(
      () => PickingDialogs.wrongProduct(
        scannedBarcode: barcode,
        expectedAddress: expectedAddress,
        expectedProduct: expectedProduct,
        expectedBarcode: expectedBarcode,
      ),
    );
  }

  void showWrongSectorDialog(String barcode, String productName, String productSector, int userSectorCode) {
    _showDialogWithFocusReturn(
      () => PickingDialogs.wrongSector(
        scannedBarcode: barcode,
        productName: productName,
        productSector: productSector,
        userSectorCode: userSectorCode,
      ),
    );
  }

  void showNoItemsForSectorDialog(int userSectorCode, VoidCallback onFinish) {
    if (!context.mounted) return;

    // Bug latente anterior: `showDialog(...)` retorna Future
    // descartado sem catch (lint discarded_futures). Embora o
    // dialog em si raramente falhe, o catch defensivo garante
    // observabilidade e satisfaz o lint.
    unawaited(
      DialogRoutes.show<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PickingDialogs.noItemsForSector(
          userSectorCode: userSectorCode,
          onFinish: () {
            if (DialogRoutes.close(dialogContext) && DialogRoutes.current(context)) onFinish();
          },
          onCancel: () {
            if (DialogRoutes.close(dialogContext) && DialogRoutes.current(context)) scanFocusNode.requestFocus();
          },
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog noItemsForSector',
          tag: 'PickingDialogManager',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void showAllItemsCompletedDialog() {
    _showDialogWithFocusReturn(() => PickingDialogs.separationComplete());
  }

  void showQuantityExceededDialog(
    String barcode,
    String productName,
    String requestedQuantity,
    String availableQuantity,
  ) {
    _showDialogWithFocusReturn(
      () => PickingDialogs.quantityExceeded(
        barcode: barcode,
        productName: productName,
        requestedQuantity: requestedQuantity,
        availableQuantity: availableQuantity,
      ),
    );
  }

  void showWrongShelfDialog(String expectedShelf, String scannedShelf) {
    _showDialogWithFocusReturn(
      () => PickingDialogs.wrongShelf(expectedShelf: expectedShelf, scannedShelf: scannedShelf),
    );
  }

  void showSaveCartAfterSectorCompletedDialog(
    int userSectorCode,
    VoidCallback onSaveCart,
    VoidCallback onContinue, {
    Listenable? changes,
    bool Function()? valid,
  }) {
    if (!context.mounted) return;

    unawaited(
      DialogRoutes.show<void>(
        context: context,
        barrierDismissible: false,
        changes: changes,
        valid: valid,
        builder: (dialogContext) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.check_circle_outline, color: AppColors.success, size: UIConstants.largeIconSize),
              const SizedBox(width: 8),
              const Text('Setor Concluído!'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.smallPadding),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(UIConstants.smallBorderRadius),
                    border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '✓ Todos os itens do seu setor foram separados!',
                        style: AppFonts.inter(fontWeight: FontWeight.bold, color: AppColors.green700),
                      ),
                      const SizedBox(height: UIConstants.smallPadding),
                      Text('Seu setor: Setor $userSectorCode', style: AppFonts.inter(color: AppColors.green600)),
                    ],
                  ),
                ),
                const SizedBox(height: UIConstants.defaultPadding),
                Text(
                  'Deseja salvar o carrinho agora ou continuar separando itens de outros setores?',
                  style: AppFonts.inter(fontSize: UIConstants.defaultFontSize),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                if (DialogRoutes.close(dialogContext) && DialogRoutes.current(context) && (valid?.call() ?? true)) {
                  onContinue();
                }
              },
              child: Text('Continuar Separando'),
            ),
            ElevatedButton(
              onPressed: () {
                if (DialogRoutes.close(dialogContext) && DialogRoutes.current(context) && (valid?.call() ?? true)) {
                  onSaveCart();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
              child: Text(
                'Salvar Carrinho',
                style: AppFonts.inter(color: Theme.of(dialogContext).colorScheme.onPrimary),
              ),
            ),
          ],
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog saveCartAfterSectorCompleted',
          tag: 'PickingDialogManager',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _showDialogWithFocusReturn(Widget Function() dialogBuilder) {
    if (!context.mounted) return;

    // Bug latente anterior: `showDialog(...).then(...)` retornava
    // Future descartado (lint discarded_futures + erros nao
    // observaveis). Agora envolvemos em `unawaited` + catchError
    // defensivo. O `_returnFocusToScanner` continua sendo chamado
    // no `.then` para preservar a semantica original (focus volta
    // ao scanner apos o dialog fechar).
    unawaited(
      DialogRoutes.show<void>(
        context: context,
        builder: (dialogContext) => dialogBuilder(),
      ).then((_) => _returnFocusToScanner()).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog (showDialogWithFocusReturn)',
          tag: 'PickingDialogManager',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _returnFocusToScanner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && DialogRoutes.current(context)) {
        FocusScope.of(context).unfocus();
        unawaited(
          Future<void>.delayed(UIConstants.shortDelay, () {
            if (context.mounted && DialogRoutes.current(context)) {
              scanFocusNode.requestFocus();
            }
          }).catchError((Object e, StackTrace s) {
            AppLogger.warning(
              'Falha ao reativar foco do scanner após dialog',
              tag: 'PickingDialogManager',
              error: e,
              stackTrace: s,
            );
          }),
        );
      }
    });
  }
}
