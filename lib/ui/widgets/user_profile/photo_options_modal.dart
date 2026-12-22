import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/feedback/action_feedback.dart';

enum _PhotoChoice { camera, gallery, remove }

class PhotoOptionsModal extends StatelessWidget {
  const PhotoOptionsModal._({required this.compact, required this.allowRemove});
  final bool compact;
  final bool allowRemove;

  static bool _picking = false;

  static Future<void> show(
    BuildContext context, {
    required bool allowRemove,
    required ValueChanged<File?> onChanged,
    required bool Function() valid,
    bool compact = false,
    ImagePicker? picker,
  }) async {
    if (_picking || !DialogRoutes.current(context) || SessionGeneration.changingServer) return;
    _picking = true;
    final generation = SessionGeneration.current;
    bool active() =>
        context.mounted && !SessionGeneration.changingServer && SessionGeneration.current == generation && valid();
    try {
      final choice = await showModalBottomSheet<_PhotoChoice>(
        context: context,
        shape: compact
            ? null
            : const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => PhotoOptionsModal._(compact: compact, allowRemove: allowRemove),
      );
      if (choice == null || !context.mounted || !active() || !DialogRoutes.current(context)) return;
      if (choice == _PhotoChoice.remove) {
        onChanged(null);
        return;
      }
      final image = await (picker ?? ImagePicker()).pickImage(
        source: choice == _PhotoChoice.camera ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (image != null && context.mounted && active() && DialogRoutes.current(context)) onChanged(File(image.path));
    } catch (error, stack) {
      AppLogger.warning('Falha ao selecionar foto', tag: 'PhotoOptionsModal', error: error, stackTrace: stack);
      if (context.mounted && active() && DialogRoutes.current(context)) {
        ScaffoldMessenger.of(
          context,
        ).showFailure('Não foi possível selecionar a foto. Tente novamente.', floating: true);
      }
    } finally {
      _picking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = [
      for (final choice in _PhotoChoice.values)
        if (choice != _PhotoChoice.remove || allowRemove) _PhotoTile(choice: choice, compact: compact),
    ];
    if (compact) return SafeArea(child: Wrap(children: options));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.lightGrey, borderRadius: BorderRadius.circular(2)),
            ),

            const SizedBox(height: 20),

            Text('Alterar Foto de Perfil', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),

            const SizedBox(height: 20),

            ...options,
          ],
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.choice, required this.compact});
  final _PhotoChoice choice;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, color, title, subtitle) = switch (choice) {
      _PhotoChoice.camera => (
        Icons.camera_alt,
        colors.primary,
        compact ? 'Câmera' : 'Tirar Foto',
        'Usar câmera do dispositivo',
      ),
      _PhotoChoice.gallery => (
        Icons.photo_library,
        colors.secondary,
        compact ? 'Galeria' : 'Escolher da Galeria',
        'Selecionar foto existente',
      ),
      _PhotoChoice.remove => (
        compact ? Icons.delete : Icons.delete_outline,
        AppColors.error,
        compact ? context.l10n.removePhoto : 'Remover Foto',
        'Usar avatar padrão',
      ),
    };
    final destructive = compact && choice == _PhotoChoice.remove;
    return ListTile(
      leading: compact
          ? Icon(icon, color: destructive ? color : null)
          : Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(icon, color: color),
            ),
      title: Text(title),
      subtitle: compact ? null : Text(subtitle),
      textColor: destructive ? color : null,
      onTap: () => DialogRoutes.close(context, choice),
    );
  }
}
