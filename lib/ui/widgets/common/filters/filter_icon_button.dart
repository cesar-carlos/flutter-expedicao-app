import 'package:material_ui/material_ui.dart';

class FilterIconButton extends StatelessWidget {
  const FilterIconButton({super.key, required this.active, required this.onPressed, required this.tooltip});
  final bool active;
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Stack(
      children: [
        const Icon(Icons.filter_alt),
        if (active)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.error, shape: BoxShape.circle),
            ),
          ),
      ],
    ),
  );
}
