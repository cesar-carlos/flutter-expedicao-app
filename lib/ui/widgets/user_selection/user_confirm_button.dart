import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/presentation/viewmodels/user_selection_viewmodel.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';

class UserConfirmButton extends StatelessWidget {
  final UserSelectionViewModel viewModel;
  final VoidCallback onConfirm;

  const UserConfirmButton({super.key, required this.viewModel, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: viewModel.state == UserSelectionState.selecting ? null : onConfirm,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.success,
          foregroundColor: AppColors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: viewModel.state == UserSelectionState.selecting
            ? SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.white),
                ),
              )
            : Text('Confirmar Seleção', style: AppFonts.inter(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
    );
  }
}
