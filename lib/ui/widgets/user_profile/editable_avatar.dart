import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';
import 'package:data7_expedicao/core/utils/avatar_utils.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/presentation/viewmodels/profile_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/photo_options_modal.dart';

class EditableAvatar extends StatelessWidget {
  final ProfileViewModel viewModel;

  const EditableAvatar({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () => _showPhotoOptions(context),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 130,
            height: 130,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [colorScheme.primary.withValues(alpha: 0.2), colorScheme.secondary.withValues(alpha: 0.1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3), width: 3),
            ),
            child: Container(
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(shape: BoxShape.circle, color: colorScheme.surface),
              child: _buildDynamicAvatar(colorScheme),
            ),
          ),

          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colorScheme.primary, colorScheme.primary.withValues(alpha: 0.8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                border: Border.all(color: colorScheme.surface, width: 3),
              ),
              child: Icon(Icons.camera_alt, color: colorScheme.onPrimary, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicAvatar(ColorScheme colorScheme) {
    final selectedPhoto = viewModel.selectedPhoto;
    final user = viewModel.currentUser;

    if (selectedPhoto != null) {
      return ClipOval(
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(shape: BoxShape.circle, color: colorScheme.surface),
          child: Image.file(
            selectedPhoto,
            width: 120,
            height: 120,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return _buildDefaultAvatar(colorScheme, user);
            },
          ),
        ),
      );
    }

    return _buildDefaultAvatar(colorScheme, user);
  }

  /// Bug latente anterior: o parametro `user` era declarado como
  /// `dynamic`, silenciando type errors em compile time. Se algum
  /// caller futuro passasse outro tipo (Map de DTO, etc), o
  /// `user?.nome` causaria `NoSuchMethodError` em runtime sem
  /// warning de analyzer. Agora tipado explicitamente como
  /// `AppUser?` (que ja era o tipo real vindo de
  /// `viewModel.currentUser`).
  Widget _buildDefaultAvatar(ColorScheme colorScheme, AppUser? user) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [colorScheme.primary.withValues(alpha: 0.8), colorScheme.secondary.withValues(alpha: 0.6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          // Bug HHHHHHHH: usar AvatarUtils.getInitials que ja foi
          // corrigido (Bug GGGGGG) para nao crashar com nomes contendo
          // multiplos espacos, e que tambem suporta sobrenome.
          AvatarUtils.getInitials(user?.nome ?? ''),
          style: AppFonts.inter(
            fontSize: UIConstants.extraHugeFontSize,
            fontWeight: FontWeight.w800,
            color: colorScheme.onPrimary,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  void _showPhotoOptions(BuildContext context) {
    final user = viewModel.currentUser;
    final photo = viewModel.selectedPhoto;
    PhotoOptionsModal.show(
      context,
      allowRemove: user?.hasPhoto == true || photo != null,
      valid: () => identical(user, viewModel.currentUser) && photo == viewModel.selectedPhoto,
      onChanged: viewModel.setSelectedPhoto,
    );
  }
}
