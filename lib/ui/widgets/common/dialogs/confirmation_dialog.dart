import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

enum ConfirmationStyle { text, filled, elevated }

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  ConfirmationStyle style = ConfirmationStyle.text,
}) async {
  final result = await DialogRoutes.show<bool>(
    context: context,
    builder: (dialog) {
      void confirm() => DialogRoutes.close(dialog, true);
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => DialogRoutes.close(dialog, false), child: Text(cancelLabel)),
          switch (style) {
            ConfirmationStyle.filled => FilledButton(onPressed: confirm, child: Text(confirmLabel)),
            ConfirmationStyle.elevated => ElevatedButton(onPressed: confirm, child: Text(confirmLabel)),
            ConfirmationStyle.text => TextButton(onPressed: confirm, child: Text(confirmLabel)),
          },
        ],
      );
    },
  );
  return result == true;
}
