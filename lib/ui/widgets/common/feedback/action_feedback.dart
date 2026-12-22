import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';

extension ActionFeedback on ScaffoldMessengerState {
  void showMessage(
    String message, {
    Color? color,
    Duration duration = UIConstants.snackBarLongDuration,
    SnackBarAction? action,
    bool floating = false,
  }) {
    showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: duration,
        action: action,
        behavior: floating ? SnackBarBehavior.floating : null,
        margin: floating ? const EdgeInsets.all(16) : null,
      ),
    );
  }

  void showFailure(String message, {bool floating = false, Duration duration = UIConstants.snackBarLongDuration}) =>
      showMessage(message, floating: floating, color: AppColors.error, duration: duration);
}
