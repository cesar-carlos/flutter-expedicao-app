import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/photo_options_modal.dart';

class ProfilePhotoSelector extends StatefulWidget {
  final File? initialImage;
  final ValueChanged<File?>? onImageChanged;
  final double size;
  final bool isRequired;

  const ProfilePhotoSelector({
    super.key,
    this.initialImage,
    this.onImageChanged,
    this.size = 120,
    this.isRequired = false,
  });

  @override
  State<ProfilePhotoSelector> createState() => _ProfilePhotoSelectorState();
}

class _ProfilePhotoSelectorState extends State<ProfilePhotoSelector> {
  File? _selectedImage;
  @override
  void initState() {
    super.initState();
    _selectedImage = widget.initialImage;
  }

  @override
  void didUpdateWidget(covariant ProfilePhotoSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Bug IIIIIIII: antes _selectedImage so era setado em initState.
    // Se o parent reconstruisse com nova initialImage (ex.: viewModel
    // emitir novo state), a UI nao atualizava — usuario via foto antiga.
    if (oldWidget.initialImage != widget.initialImage) {
      _selectedImage = widget.initialImage;
    }
  }

  void _showImageOptions() {
    final photo = _selectedImage;
    PhotoOptionsModal.show(
      context,
      compact: true,
      allowRemove: photo != null,
      valid: () => _selectedImage == photo,
      onChanged: (image) {
        setState(() => _selectedImage = image);
        widget.onImageChanged?.call(image);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      children: [
        GestureDetector(
          onTap: _showImageOptions,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colorScheme.surfaceContainerHighest,
              border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3), width: 2),
            ),
            child: _selectedImage != null
                ? ClipOval(
                    child: Image.file(_selectedImage!, width: widget.size, height: widget.size, fit: BoxFit.cover),
                  )
                : Icon(Icons.person, size: widget.size * 0.5, color: colorScheme.onSurfaceVariant),
          ),
        ),

        const SizedBox(height: 12),

        TextButton.icon(
          onPressed: _showImageOptions,
          icon: Icon(_selectedImage != null ? Icons.edit : Icons.add_a_photo, size: 18),
          label: Text(_selectedImage != null ? context.l10n.changePhoto : context.l10n.addPhoto),
        ),

        if (widget.isRequired) ...[
          const SizedBox(height: 4),
          Text('* Obrigatório', style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.error)),
        ],
      ],
    );
  }
}

class ProfilePhotoValidator {
  static String? validate(File? image, {bool isRequired = false}) {
    if (isRequired && image == null) {
      return 'Por favor, adicione uma foto de perfil';
    }
    return null;
  }
}
