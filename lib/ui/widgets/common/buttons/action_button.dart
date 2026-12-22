import 'package:material_ui/material_ui.dart';

class ButtonProgress extends StatelessWidget {
  const ButtonProgress({super.key, required this.size, this.color, this.strokeWidth = 2});
  final double size;
  final Color? color;
  final double strokeWidth;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(
      strokeWidth: strokeWidth,
      valueColor: color == null ? null : AlwaysStoppedAnimation<Color>(color!),
    ),
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.onPressed,
    required this.isLoading,
    required this.style,
    required this.label,
    required this.progress,
    this.icon,
    this.outlined = false,
    this.showLoadingText = false,
  });
  final VoidCallback? onPressed;
  final bool isLoading;
  final ButtonStyle style;
  final Text label;
  final Widget? icon;
  final ButtonProgress progress;
  final bool outlined;
  final bool showLoadingText;

  @override
  Widget build(BuildContext context) {
    final action = isLoading ? null : onPressed;
    final caption = isLoading && showLoadingText ? Text('Carregando...', style: label.style) : label;
    if (icon == null) {
      final child = isLoading && !showLoadingText ? progress : caption;
      return outlined
          ? OutlinedButton(onPressed: action, style: style, child: child)
          : ElevatedButton(onPressed: action, style: style, child: child);
    }
    final leading = isLoading ? progress : icon!;

    return outlined
        ? OutlinedButton.icon(onPressed: action, style: style, icon: leading, label: caption)
        : ElevatedButton.icon(onPressed: action, style: style, icon: leading, label: caption);
  }
}
