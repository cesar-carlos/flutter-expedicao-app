import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';

extension ActionFeedback on ScaffoldMessengerState {
  void showMessage(
    String message, {
    Color? color,
    Duration duration = UIConstants.snackBarLongDuration,
    SnackBarAction? action,
  }) {
    showSnackBar(SnackBar(content: Text(message), backgroundColor: color, duration: duration, action: action));
  }

  void showFailure(String message, {Duration duration = UIConstants.snackBarLongDuration}) =>
      showMessage(message, color: AppColors.error, duration: duration);
}
