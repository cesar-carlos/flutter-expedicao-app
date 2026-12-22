import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/routing/app_router.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';

class ConfigBackButton extends StatelessWidget {
  const ConfigBackButton({super.key});

  @override
  Widget build(BuildContext context) =>
      IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => _handleBack(context));

  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
      return;
    }

    final authStatus = context.read<AuthViewModel>().status;
    if (authStatus == AuthStatus.authenticated) {
      context.go(AppRouter.home);
      return;
    }

    context.go(AppRouter.login);
  }
}
