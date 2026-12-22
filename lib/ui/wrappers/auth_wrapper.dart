import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/user_selection_viewmodel.dart';
import 'package:data7_expedicao/ui/screens/login_screen.dart';
import 'package:data7_expedicao/ui/screens/scanner_screen.dart';
import 'package:data7_expedicao/ui/screens/splash_screen.dart';
import 'package:data7_expedicao/ui/widgets/auth/logout_confirmation.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/ui/wrappers/user_selection_wrapper.dart';

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthViewModel>(
      builder: (context, authViewModel, child) {
        switch (authViewModel.status) {
          case AuthStatus.initial:
          case AuthStatus.loading:
            return const SplashScreen();

          case AuthStatus.unauthenticated:
          case AuthStatus.error:
            return const LoginScreen();

          case AuthStatus.needsUserSelection:
            return ChangeNotifierProvider(
              create: (_) => locator<UserSelectionViewModel>(),
              child: const UserSelectionWrapper(),
            );

          case AuthStatus.authenticated:
            return const HomeScreen();
        }
      },
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar.withUserInfo(
        title: 'Data7 Expedição',
        replaceWithUserName: true,
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'logout') {
                unawaited(confirmLogout(context));
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.exit_to_app, color: Theme.of(context).colorScheme.onSurface),
                    const SizedBox(width: 8),
                    const Text('Sair'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: const ScannerScreen(),
    );
  }
}
