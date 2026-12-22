import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';

enum _Variant { document, cart, grid }

class ExpeditionStatusChip extends StatelessWidget {
  const ExpeditionStatusChip.document(this.status, {super.key}) : _variant = _Variant.document, icon = null;
  const ExpeditionStatusChip.cart(this.status, {super.key, required this.icon}) : _variant = _Variant.cart;
  const ExpeditionStatusChip.grid(this.status, {super.key}) : _variant = _Variant.grid, icon = null;

  final ExpeditionSituation? status;
  final IconData? icon;
  final _Variant _variant;

  @override
  Widget build(BuildContext context) {
    final background = status?.color ?? AppColors.grey;
    // A partir desta luminância o texto preto oferece contraste maior que o branco.
    final foreground = background.computeLuminance() > 0.179 ? AppColors.black : AppColors.white;
    final textTheme = Theme.of(context).textTheme;
    final (padding, radius, style) = switch (_variant) {
      _Variant.document => (const EdgeInsets.symmetric(horizontal: 16, vertical: 8), 20.0, textTheme.labelMedium),
      _Variant.cart => (
        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        UIConstants.extraLargeBorderRadius,
        textTheme.labelSmall,
      ),
      _Variant.grid => (
        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        12.0,
        textTheme.labelSmall?.copyWith(fontSize: UIConstants.extraSmallFontSize),
      ),
    };
    final label = Text(
      status?.description ?? 'N/A',
      style: style?.copyWith(
        color: foreground,
        fontWeight: _variant == _Variant.grid ? FontWeight.bold : FontWeight.w600,
      ),
    );
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: _variant == _Variant.cart
            ? [BoxShadow(color: background.withValues(alpha: 0.3), blurRadius: 4, offset: const Offset(0, 2))]
            : null,
      ),
      child: icon == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: foreground, size: UIConstants.smallIconSize),
                const SizedBox(width: 4),
                Flexible(child: label),
              ],
            ),
    );
  }
}
