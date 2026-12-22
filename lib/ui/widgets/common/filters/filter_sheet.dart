import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/common/buttons/action_button.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class FilterSheet extends StatelessWidget {
  const FilterSheet({
    super.key,
    required this.title,
    required this.active,
    required this.loading,
    required this.onClear,
    required this.onApply,
    required this.child,
    this.spacing = 16,
    this.scrollAll = false,
    this.maxHeight,
  });
  final String title;
  final bool active;
  final bool loading;
  final Widget child;
  final VoidCallback onClear;
  final VoidCallback onApply;
  final double spacing;
  final bool scrollAll;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.filter_alt, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            ),
            if (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Ativos',
                  style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.primary, fontWeight: FontWeight.bold),
                ),
              ),
            const SizedBox(width: 8),
            IconButton(onPressed: () => DialogRoutes.close(context), icon: const Icon(Icons.close)),
          ],
        ),
        SizedBox(height: spacing),
        if (scrollAll)
          child
        else
          Flexible(
            fit: maxHeight == null ? FlexFit.tight : FlexFit.loose,
            child: SingleChildScrollView(child: child),
          ),
        SizedBox(height: spacing),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(onPressed: loading ? null : onClear, child: const Text('Limpar Filtros')),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton(
                onPressed: loading ? null : onApply,
                child: loading ? const ButtonProgress(size: 16) : const Text('Aplicar Filtros'),
              ),
            ),
          ],
        ),

        SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
      ],
    );
    return Container(
      constraints: maxHeight == null ? null : BoxConstraints(maxHeight: maxHeight!),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: scrollAll ? SingleChildScrollView(child: content) : content,
    );
  }
}
