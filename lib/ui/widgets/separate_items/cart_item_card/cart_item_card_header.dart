import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/expedition_status_chip.dart';

class CartItemCardHeader extends StatelessWidget {
  final ExpeditionCartRouteInternshipConsultationModel cart;
  final bool isActive;
  final bool isFinalized;
  final Color situationColor;

  const CartItemCardHeader({
    super.key,
    required this.cart,
    required this.isActive,
    required this.isFinalized,
    required this.situationColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(UIConstants.smallPadding),
          decoration: BoxDecoration(
            color: situationColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(UIConstants.defaultBorderRadius),
          ),
          child: Icon(Icons.shopping_cart, color: situationColor, size: UIConstants.mediumIconSize),
        ),
        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: situationColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(UIConstants.smallBorderRadius),
                      ),
                      child: Text(
                        '#${cart.codCarrinho}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: situationColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ExpeditionStatusChip.cart(
                      cart.situacao,
                      icon: isFinalized
                          ? Icons.check_circle_outline
                          : isActive
                          ? Icons.play_circle_outline
                          : Icons.pause_circle_outline,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),

              Text(
                cart.nomeCarrinho,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: colorScheme.onSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
