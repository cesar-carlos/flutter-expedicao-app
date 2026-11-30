import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';

class DiscardChangesDialog extends StatelessWidget {
  const DiscardChangesDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(context: context, builder: (dialogContext) => const DiscardChangesDialog()).catchError((
      Object e,
      StackTrace s,
    ) {
      AppLogger.warning(
        'Falha ao exibir dialog de descartar alterações',
        tag: 'DiscardChangesDialog',
        error: e,
        stackTrace: s,
      );
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 24),
          const SizedBox(width: 12),
          const Text('Descartar Alterações?'),
        ],
      ),
      content: const Text('Você possui alterações não salvas. Deseja descartar essas alterações e voltar?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancelar', style: AppFonts.inter(color: theme.colorScheme.primary)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.warning,
            foregroundColor: theme.colorScheme.onError,
          ),
          child: const Text('Descartar'),
        ),
      ],
    );
  }
}
