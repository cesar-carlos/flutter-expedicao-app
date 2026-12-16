import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/stock_shortage_button.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';

Future<void> _applyPickingQuantityEdit({
  required BuildContext dialogContext,
  required TextEditingController controller,
  required SeparateItemConsultationModel item,
  required CardPickingViewModel viewModel,
}) async {
  try {
    final newQuantity = StockShortageQuantity.parse(controller.text, localized: true);
    if (newQuantity.compareTo(item.physicalTarget) <= 0) {
      final result = await viewModel.updateExactWithSync(item.item, newQuantity);
      if (!dialogContext.mounted) return;
      Navigator.of(dialogContext).pop();
      ScaffoldMessenger.of(dialogContext).showSnackBar(
        SnackBar(content: Text(result.message), backgroundColor: result.isSuccess ? Colors.green : AppColors.error),
      );
    } else {
      if (!dialogContext.mounted) return;
      ScaffoldMessenger.of(
        dialogContext,
      ).showSnackBar(const SnackBar(content: Text('Quantidade inválida'), backgroundColor: AppColors.error));
    }
  } on StockShortageQuantityFailure catch (e) {
    if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(e.message)));
  } catch (e, stackTrace) {
    AppLogger.warning(
      'Falha ao aplicar quantidade editada',
      tag: 'PickingProductListItem',
      error: e,
      stackTrace: stackTrace,
    );
  }
}

Future<void> _applyPickingQuantityRemoval({
  required BuildContext dialogContext,
  required SeparateItemConsultationModel item,
  required CardPickingViewModel viewModel,
}) async {
  try {
    final result = await viewModel.updatePickedQuantityWithSync(item.item, 0);
    if (!dialogContext.mounted) return;
    Navigator.of(dialogContext).pop();
    ScaffoldMessenger.of(dialogContext).showSnackBar(
      SnackBar(content: Text(result.message), backgroundColor: result.isSuccess ? AppColors.warning : AppColors.error),
    );
  } catch (e, stackTrace) {
    AppLogger.warning(
      'Falha ao remover separação do produto',
      tag: 'PickingProductListItem',
      error: e,
      stackTrace: stackTrace,
    );
  }
}

class PickingProductListItem extends StatelessWidget {
  final SeparateItemConsultationModel item;
  final CardPickingViewModel viewModel;
  final bool isCompleted;
  final bool allowEdit;
  final bool allowShortage;

  const PickingProductListItem({
    super.key,
    required this.item,
    required this.viewModel,
    required this.isCompleted,
    this.allowEdit = false,
    this.allowShortage = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final statusColor = isCompleted ? AppColors.success : AppColors.warning;
    final pickedQuantity = viewModel.picked(item.item).display;
    final totalQuantity = item.physicalTarget.display;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shadowColor: statusColor.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: statusColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [statusColor.withValues(alpha: 0.05), statusColor.withValues(alpha: 0.02)],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (allowShortage) StockShortageButton(item: item, viewModel: viewModel),
            _buildHeader(context, theme, colorScheme, statusColor),

            const SizedBox(height: 12),

            _buildProductInfo(context, theme, colorScheme),

            const SizedBox(height: 12),

            _buildQuantityAndActions(context, theme, colorScheme, statusColor, pickedQuantity, totalQuantity),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ThemeData theme, ColorScheme colorScheme, Color statusColor) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(8)),
          child: Icon(isCompleted ? Icons.check_circle : Icons.pending_actions, color: statusColor, size: 20),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Endereço',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                item.enderecoDescricao ?? 'Não informado',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: statusColor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: statusColor, borderRadius: BorderRadius.circular(12)),
          child: Text(
            isCompleted ? 'Separado' : 'Pendente',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildProductInfo(BuildContext context, ThemeData theme, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Produto',
          style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        Text(
          item.nomeProduto,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),

        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Código',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text('${item.codProduto}', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Setor',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    item.nomeSetorEstoque ?? 'Não informado',
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Unidade',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(item.codUnidadeMedida, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuantityAndActions(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    Color statusColor,
    String pickedQuantity,
    String totalQuantity,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quantidades',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      'Separado: ',
                      style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                    Text(
                      pickedQuantity,
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold, color: statusColor),
                    ),
                    Text(
                      ' / $totalQuantity ${item.codUnidadeMedida}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (allowEdit && isCompleted) ...[
            const SizedBox(width: 12),
            Column(
              children: [
                IconButton(
                  onPressed: () => _showEditQuantityDialog(context),
                  icon: const Icon(Icons.edit),
                  iconSize: 20,
                  tooltip: 'Editar quantidade',
                  style: IconButton.styleFrom(
                    backgroundColor: statusColor.withValues(alpha: 0.1),
                    foregroundColor: statusColor,
                  ),
                ),
                const SizedBox(height: 4),
                IconButton(
                  onPressed: () => _showDeleteDialog(context),
                  icon: const Icon(Icons.delete),
                  iconSize: 20,
                  tooltip: 'Remover separação',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.error.withValues(alpha: 0.1),
                    foregroundColor: AppColors.error,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showEditQuantityDialog(BuildContext context) {
    final controller = TextEditingController(text: viewModel.picked(item.item).display);

    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Editar Quantidade'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Produto: ${item.nomeProduto}'),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Quantidade separada',
                  suffixText: item.codUnidadeMedida,
                  border: const OutlineInputBorder(),
                ),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                unawaited(
                  _applyPickingQuantityEdit(
                    dialogContext: dialogContext,
                    controller: controller,
                    item: item,
                    viewModel: viewModel,
                  ).catchError((Object e, StackTrace s) {
                    AppLogger.warning(
                      'Falha não tratada ao salvar quantidade editada',
                      tag: 'PickingProductListItem',
                      error: e,
                      stackTrace: s,
                    );
                  }),
                );
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog de edição de quantidade',
          tag: 'PickingProductListItem',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Remover Separação'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tem certeza que deseja remover a separação deste produto?'),
              const SizedBox(height: 8),
              Text('Produto: ${item.nomeProduto}'),
              Text('Quantidade separada: ${viewModel.picked(item.item).display} ${item.codUnidadeMedida}'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                unawaited(
                  _applyPickingQuantityRemoval(
                    dialogContext: dialogContext,
                    item: item,
                    viewModel: viewModel,
                  ).catchError((Object e, StackTrace s) {
                    AppLogger.warning(
                      'Falha não tratada ao remover separação',
                      tag: 'PickingProductListItem',
                      error: e,
                      stackTrace: s,
                    );
                  }),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              child: Text('Remover', style: AppFonts.inter(color: AppColors.white)),
            ),
          ],
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog de remoção de separação',
          tag: 'PickingProductListItem',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }
}
