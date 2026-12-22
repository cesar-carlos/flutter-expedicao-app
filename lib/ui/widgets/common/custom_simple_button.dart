import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/ui/widgets/common/buttons/action_button.dart';

class CustomSimpleButton extends StatelessWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final double? borderRadius;
  final bool isLoading;
  final bool isOutlined;
  final double? iconSize;
  final TextStyle? textStyle;
  final double? elevation;

  const CustomSimpleButton({
    super.key,
    required this.text,
    this.icon,
    this.onPressed,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.padding,
    this.borderRadius,
    this.isLoading = false,
    this.isOutlined = false,
    this.iconSize,
    this.textStyle,
    this.elevation,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final effectiveBackgroundColor = backgroundColor ?? colorScheme.primary;
    final color = foregroundColor ?? (isOutlined ? effectiveBackgroundColor : colorScheme.onPrimary);
    final effectiveBorderColor = borderColor ?? (isOutlined ? effectiveBackgroundColor : AppColors.transparent);
    final effectivePadding = padding ?? const EdgeInsets.symmetric(vertical: 16, horizontal: 24);
    final effectiveBorderRadius = borderRadius ?? 12.0;
    final effectiveIconSize = iconSize ?? 20.0;
    final effectiveElevation = elevation ?? (isOutlined ? 0 : 2);

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(effectiveBorderRadius));
    final style = isOutlined
        ? OutlinedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: AppColors.transparent,
            side: BorderSide(color: effectiveBorderColor),
            padding: effectivePadding,
            shape: shape,
          )
        : ElevatedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: effectiveBackgroundColor,
            padding: effectivePadding,
            shape: shape,
            elevation: effectiveElevation,
          );
    return SizedBox(
      width: double.infinity,
      child: ActionButton(
        onPressed: onPressed,
        isLoading: isLoading,
        outlined: isOutlined,
        style: style,
        showLoadingText: true,
        progress: ButtonProgress(color: color, size: effectiveIconSize),
        icon: icon == null ? null : Icon(icon, size: effectiveIconSize, color: color),
        label: Text(
          text,
          style: textStyle ?? theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold, color: color),
        ),
      ),
    );
  }
}

extension CustomSimpleButtonVariations on CustomSimpleButton {
  static CustomSimpleButton primary({
    required String text,
    IconData? icon,
    VoidCallback? onPressed,
    bool isLoading = false,
  }) {
    return CustomSimpleButton(text: text, icon: icon, onPressed: onPressed, isLoading: isLoading);
  }

  static CustomSimpleButton outlined({
    required String text,
    IconData? icon,
    VoidCallback? onPressed,
    Color? color,
    bool isLoading = false,
  }) {
    return CustomSimpleButton(
      text: text,
      icon: icon,
      onPressed: onPressed,
      foregroundColor: color,
      borderColor: color,
      isOutlined: true,
      isLoading: isLoading,
    );
  }

  static CustomSimpleButton secondary({
    required String text,
    IconData? icon,
    VoidCallback? onPressed,
    bool isLoading = false,
  }) {
    return CustomSimpleButton(
      text: text,
      icon: icon,
      onPressed: onPressed,
      backgroundColor: null,
      foregroundColor: null,
      isLoading: isLoading,
    );
  }

  static CustomSimpleButton danger({
    required String text,
    IconData? icon,
    VoidCallback? onPressed,
    bool isLoading = false,
  }) {
    return CustomSimpleButton(
      text: text,
      icon: icon,
      onPressed: onPressed,
      backgroundColor: AppColors.error,
      foregroundColor: AppColors.white,
      isLoading: isLoading,
    );
  }
}
