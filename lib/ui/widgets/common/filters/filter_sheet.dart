import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/common/buttons/action_button.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class FilterSheet extends StatefulWidget {
  const FilterSheet({
    super.key,
    required this.title,
    required this.active,
    required this.loading,
    required this.onClear,
    required this.onApply,
    required this.child,
    this.spacing = 16,
    this.canSubmit,
    this.applyEnabled = true,
    this.scrollAll = false,
    this.maxHeight,
  });
  final String title;
  final bool active;
  final bool loading;
  final bool applyEnabled;
  final Widget child;
  final VoidCallback onClear;
  final VoidCallback onApply;
  final double spacing;
  final bool scrollAll;
  final double? maxHeight;

  final bool Function()? canSubmit;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  final _fieldsKey = GlobalKey();
  bool _submitted = false;

  void _submit({required bool clear}) {
    if (!mounted ||
        (!clear && !widget.applyEnabled) ||
        _submitted ||
        widget.loading ||
        widget.canSubmit?.call() == false) {
      return;
    }
    if (!DialogRoutes.close(context)) return;
    _submitted = true;
    (clear ? widget.onClear : widget.onApply)();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final header = Row(
      children: [
        Icon(Icons.filter_alt, color: colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(widget.title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        ),
        if (widget.active)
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
    );
    final loading = widget.loading;
    final actions = Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: loading ? null : () => _submit(clear: true),
            child: const Text('Limpar Filtros'),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton(
            onPressed: loading || !widget.applyEnabled ? null : () => _submit(clear: false),
            child: loading ? const ButtonProgress(size: 16) : const Text('Aplicar Filtros'),
          ),
        ),
      ],
    );
    final gap = SizedBox(height: widget.spacing);
    final fields = KeyedSubtree(key: _fieldsKey, child: widget.child);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        constraints: widget.maxHeight == null ? null : BoxConstraints(maxHeight: widget.maxHeight!),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            const inset = EdgeInsets.all(24);
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final scroll =
                widget.scrollAll || keyboard > 0 || bounds.maxHeight < 360 * scale || bounds.maxWidth < 320 * scale;
            if (scroll) {
              return SingleChildScrollView(
                padding: inset,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [header, gap, fields, gap, actions],
                ),
              );
            }
            return Padding(
              padding: inset,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  gap,
                  Flexible(
                    fit: widget.maxHeight == null ? FlexFit.tight : FlexFit.loose,
                    child: SingleChildScrollView(child: fields),
                  ),
                  gap,
                  actions,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
