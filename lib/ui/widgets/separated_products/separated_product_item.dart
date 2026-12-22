import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/feedback/action_feedback.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' as intl;

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_text_styles.dart';
import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/separated_products_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/custom_flat_button.dart';

class SeparatedProductItem extends StatelessWidget {
  final SeparationItemConsultationModel item;
  final SeparatedProductsViewModel? viewModel;

  const SeparatedProductItem({super.key, required this.item, this.viewModel});

  static const EdgeInsets _dialogSpacing = EdgeInsets.only(top: 8);
  static const double _warningIconSize = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: item.situacao.color.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.location_on, color: item.situacao.color, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.enderecoDescricao ?? 'Endereço não definido',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: item.situacao.color,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: item.situacao.color, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_getSituationIcon(item.situacao), color: AppColors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            item.situacao.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.nomeProduto, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),

                Row(
                  children: [
                    Expanded(
                      child: _buildInfoChip(
                        context,
                        icon: Icons.inventory_2,
                        label: 'Quantidade',
                        value: '${item.exactQuantity.display} ${item.codUnidadeMedida}',
                        color: AppColors.info,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildInfoChip(
                        context,
                        icon: Icons.warehouse,
                        label: 'Setor',
                        value: item.nomeSetorEstoque ?? 'N/A',
                        color: AppColors.purple,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.person, size: 16, color: colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Separado por: ${item.nomeSeparador}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.access_time, size: 16, color: colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Text(
                            _formatDateTime(item.dataSeparacao, item.horaSeparacao),
                            style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (item.codigoBarras != null && item.codigoBarras!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.qr_code, size: 16, color: colorScheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.codigoBarras!,
                            style: AppTextStyles.code(
                              context,
                              color: colorScheme.onSurfaceVariant,
                            ).copyWith(fontSize: theme.textTheme.bodySmall?.fontSize),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          if ((item.situacao == ExpeditionItemSituation.separado ||
                  (StockShortageFeature.isEnabled && item.situacao == ExpeditionItemSituation.quebraEstoque)) &&
              viewModel != null &&
              viewModel!.canCancelItems)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                ),
              ),
              child: CustomFlatButtonVariations.outlined(
                text: item.situacao == ExpeditionItemSituation.quebraEstoque ? 'Cancelar falta' : 'Excluir Item',
                onPressed: (viewModel!.isItemBeingCancelled(item.item) || !viewModel!.isCartInSeparationStatus)
                    ? null
                    : () => _showDeleteDialog(context),
                isLoading: viewModel!.isItemBeingCancelled(item.item),
                textColor: viewModel!.isCartInSeparationStatus ? theme.colorScheme.error : AppColors.grey,
                borderColor: viewModel!.isCartInSeparationStatus ? theme.colorScheme.error : AppColors.grey,
                icon: Icons.delete_outline,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: color.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date, String time) {
    final dateFormat = intl.DateFormat('dd/MM/yyyy');
    final formattedDate = dateFormat.format(date);
    return '$formattedDate às $time';
  }

  IconData _getSituationIcon(ExpeditionItemSituation situation) {
    switch (situation) {
      case ExpeditionItemSituation.quebraEstoque:
        return Icons.inventory_2_outlined;
      case ExpeditionItemSituation.separado:
        return Icons.check;
      case ExpeditionItemSituation.cancelado:
        return Icons.cancel;
      case ExpeditionItemSituation.pendente:
        return Icons.pending;
      case ExpeditionItemSituation.conferido:
        return Icons.verified;
      case ExpeditionItemSituation.embalado:
        return Icons.inventory;
      case ExpeditionItemSituation.entregue:
        return Icons.local_shipping;
      case ExpeditionItemSituation.expedido:
        return Icons.send;
      case ExpeditionItemSituation.pausado:
        return Icons.pause;
      case ExpeditionItemSituation.reiniciado:
        return Icons.refresh;
      case ExpeditionItemSituation.finalizado:
        return Icons.done_all;
      case ExpeditionItemSituation.armazenar:
        return Icons.warehouse;
      case ExpeditionItemSituation.vazio:
        return Icons.remove_circle_outline;
    }
  }

  void _showDeleteDialog(BuildContext context) {
    final vm = viewModel;
    if (vm == null) return;
    if (item.situacao == ExpeditionItemSituation.quebraEstoque) {
      unawaited(_cancelShortage(context, vm));
      return;
    }

    unawaited(
      DialogRoutes.show<void>(
        context: context,
        builder: (dialogContext) => _buildDeleteDialog(dialogContext),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning('Falha ao exibir dialog de exclusão', tag: 'SeparatedProductItem', error: e, stackTrace: s);
      }),
    );
  }

  Future<void> _cancelShortage(BuildContext context, SeparatedProductsViewModel vm) async {
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final ok = await vm.deleteItem(
      item,
      confirmMark: (mark) async {
        if (!context.mounted) return false;
        return await DialogRoutes.show<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                scrollable: true,
                title: const Text('Cancelar falta de estoque?'),
                content: Text(
                  '${item.nomeProduto}\nFalta: ${mark.total.wireValue.replaceAll(".", ",")} ${mark.row.codUnidadeMedida}\nA quantidade física será mantida.',
                ),
                actions: [
                  TextButton(onPressed: () => DialogRoutes.close(dialog, false), child: const Text('Manter')),
                  FilledButton(onPressed: () => DialogRoutes.close(dialog, true), child: const Text('Cancelar falta')),
                ],
              ),
            ) ??
            false;
      },
    );
    if (!messenger.mounted || (!ok && vm.errorMessage == null)) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(ok ? 'Falta cancelada.' : vm.errorMessage ?? 'Confira a falta.'),
        backgroundColor: ok ? AppColors.success : errorColor,
      ),
    );
  }

  Widget _buildDeleteDialog(BuildContext dialogContext) {
    final theme = Theme.of(dialogContext);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      title: _buildDialogTitle(dialogContext, colorScheme),
      content: _buildDialogContent(dialogContext, theme),
      actions: _buildDialogActions(dialogContext, colorScheme),
    );
  }

  Widget _buildDialogTitle(BuildContext context, ColorScheme colorScheme) {
    return Row(
      children: [
        Icon(Icons.warning, color: colorScheme.error, size: _warningIconSize),
        const SizedBox(width: 8),
        const Text('Excluir Item'),
      ],
    );
  }

  Widget _buildDialogContent(BuildContext context, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Deseja realmente excluir este item?'),
        Padding(
          padding: _dialogSpacing,
          child: Text(
            'Esta ação não pode ser desfeita.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error, fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: _dialogSpacing,
          child: Text(
            'Produto: ${item.nomeProduto}',
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Text('Quantidade: ${item.exactQuantity.display} ${item.codUnidadeMedida}', style: theme.textTheme.bodyMedium),
      ],
    );
  }

  List<Widget> _buildDialogActions(BuildContext context, ColorScheme colorScheme) {
    return [
      TextButton(onPressed: () => DialogRoutes.close(context), child: const Text('Não')),
      FilledButton.tonal(
        onPressed: () {
          unawaited(
            _handleDeleteConfirmation(context).catchError((Object e, StackTrace s) {
              AppLogger.warning(
                'Falha não tratada ao excluir item separado',
                tag: 'SeparatedProductItem',
                error: e,
                stackTrace: s,
              );
            }),
          );
        },
        style: FilledButton.styleFrom(backgroundColor: colorScheme.errorContainer, foregroundColor: colorScheme.error),
        child: const Text('Sim, Excluir'),
      ),
    ];
  }

  Future<void> _handleDeleteConfirmation(BuildContext dialogContext) async {
    final messenger = ScaffoldMessenger.of(dialogContext);
    final errorColor = Theme.of(dialogContext).colorScheme.error;
    if (!DialogRoutes.close(dialogContext)) return;

    final success = await viewModel!.deleteItem(item);

    if (!messenger.mounted) return;
    if (success) {
      messenger.showMessage('Item excluído com sucesso!', color: AppColors.success);
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(viewModel!.errorMessage ?? 'Erro ao excluir item'), backgroundColor: errorColor),
      );
    }
  }
}
