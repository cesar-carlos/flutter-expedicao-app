import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/dialogs/confirmation_dialog.dart';

Future<void> confirmLogout(BuildContext context, {bool fromDrawer = false}) async {
  try {
    final auth = context.read<AuthViewModel>();
    final confirmed = await confirmAction(
      context,
      title: 'Confirmar Saída',
      message: 'Deseja realmente sair do aplicativo?',
      confirmLabel: 'Sair',
    );
    if (!confirmed ||
        !context.mounted ||
        !DialogRoutes.current(context) ||
        !identical(auth, context.read<AuthViewModel>())) {
      return;
    }
    if (fromDrawer) Scaffold.of(context).closeDrawer();
    await auth.logout();
  } catch (error, stack) {
    AppLogger.warning('Falha ao confirmar saída', tag: 'Logout', error: error, stackTrace: stack);
  }
}
