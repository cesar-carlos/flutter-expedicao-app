import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';

class PickingOptionsMenu extends StatelessWidget {
  final ValueChanged<String> onSelected;
  final String shortageLabel;
  final bool shortageEnabled;

  const PickingOptionsMenu({
    super.key,
    required this.onSelected,
    required this.shortageLabel,
    required this.shortageEnabled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurfaceVariant;
    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'pending',
          child: Row(
            children: [
              Icon(Icons.pending_actions, color: AppColors.warning, size: 20),
              SizedBox(width: 12),
              Expanded(child: Text('Produtos Pendentes')),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'completed',
          child: Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.success, size: 20),
              SizedBox(width: 12),
              Expanded(child: Text('Produtos Separados')),
            ],
          ),
        ),
        if (StockShortageFeature.isEnabled)
          PopupMenuItem(
            value: 'stock_shortage',
            enabled: shortageEnabled,
            child: Row(
              children: [
                Icon(Icons.inventory_2_outlined, color: shortageEnabled ? iconColor : theme.disabledColor, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(shortageLabel)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'cart_info',
          child: Row(
            children: [
              Icon(Icons.info_outline, color: iconColor, size: 20),
              const SizedBox(width: 12),
              const Expanded(child: Text('Informações do Carrinho')),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'progress',
          child: Row(
            children: [
              Icon(Icons.analytics_outlined, color: iconColor, size: 20),
              const SizedBox(width: 12),
              const Expanded(child: Text('Progresso da Separação')),
            ],
          ),
        ),
      ],
      icon: const Icon(Icons.more_vert),
      tooltip: 'Mais opções',
    );
  }
}
