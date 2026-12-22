import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/ui/widgets/common/buttons/action_button.dart';

class CustomFlatButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Color? textColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final TextStyle? textStyle;
  final IconData? icon;
  final double? borderRadius;
  final bool isOutlined;

  const CustomFlatButton({
    super.key,
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.textColor,
    this.backgroundColor,
    this.borderColor,
    this.padding,
    this.textStyle,
    this.icon,
    this.borderRadius,
    this.isOutlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final color = textColor ?? (isOutlined ? colorScheme.primary : colorScheme.onPrimary);
    final effectiveBackgroundColor = backgroundColor ?? (isOutlined ? AppColors.transparent : colorScheme.primary);
    final effectiveBorderColor = borderColor ?? (isOutlined ? colorScheme.primary : effectiveBackgroundColor);

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(borderRadius ?? 8));
    final inset = padding ?? const EdgeInsets.symmetric(vertical: 16);
    final style = isOutlined
        ? OutlinedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: effectiveBackgroundColor,
            side: BorderSide(color: effectiveBorderColor),
            padding: inset,
            shape: shape,
            elevation: 0,
          )
        : ElevatedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: effectiveBackgroundColor,
            padding: inset,
            shape: shape,
            elevation: 0,
            shadowColor: AppColors.transparent,
          );
    return SizedBox(
      width: double.infinity,
      child: ActionButton(
        onPressed: onPressed,
        isLoading: isLoading,
        outlined: isOutlined,
        style: style,
        showLoadingText: true,
        progress: ButtonProgress(color: color, size: 16),
        icon: icon == null ? const SizedBox.square(dimension: 18) : Icon(icon, size: 18),
        label: Text(
          text,
          style: textStyle ?? theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600, color: color),
        ),
      ),
    );
  }
}

extension CustomFlatButtonVariations on CustomFlatButton {
  static CustomFlatButton textStyle({
    required String text,
    VoidCallback? onPressed,
    bool isLoading = false,
    Color? textColor,
    IconData? icon,
    TextStyle? textStyle,
  }) {
    return CustomFlatButton(
      text: text,
      onPressed: onPressed,
      isLoading: isLoading,
      textColor: textColor,
      backgroundColor: AppColors.transparent,
      borderColor: AppColors.transparent,
      icon: icon,
      textStyle: textStyle,
      padding: const EdgeInsets.symmetric(vertical: 12),
      borderRadius: 6,
    );
  }

  static CustomFlatButton outlined({
    required String text,
    VoidCallback? onPressed,
    bool isLoading = false,
    Color? textColor,
    Color? borderColor,
    IconData? icon,
  }) {
    return CustomFlatButton(
      text: text,
      onPressed: onPressed,
      isLoading: isLoading,
      textColor: textColor,
      borderColor: borderColor,
      icon: icon,
      isOutlined: true,
      borderRadius: 8,
    );
  }
}
