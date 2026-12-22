import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/routing/app_router.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/auth/logout_confirmation.dart';
import 'package:data7_expedicao/ui/widgets/config/config_back_button.dart';

class _Auth extends Fake with ChangeNotifier implements AuthViewModel {
  _Auth(this.status);
  @override
  final AuthStatus status;
  int logouts = 0;
  @override
  Future<void> logout() async {
    logouts++;
  }
}

void main() {
  for (final status in [AuthStatus.authenticated, AuthStatus.unauthenticated]) {
    testWidgets('should use session fallback when there is no previous route ($status)', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: ConfigBackButton()),
          ),
          GoRoute(path: AppRouter.home, builder: (_, _) => const Text('Início')),
          GoRoute(path: AppRouter.login, builder: (_, _) => const Text('Login')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthViewModel>.value(
          value: _Auth(status),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text(status == AuthStatus.authenticated ? 'Início' : 'Login'), findsOneWidget);
    });
  }
  testWidgets('should pop only the settings route when a previous route exists', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Anterior')),
        GoRoute(
          path: '/settings',
          builder: (_, _) => const Scaffold(body: ConfigBackButton()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push<void>('/settings');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Anterior'), findsOneWidget);
  });
  testWidgets('should close the drawer and log out only once when logout is confirmed', (tester) async {
    final auth = _Auth(AuthStatus.authenticated);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthViewModel>.value(
        value: auth,
        child: MaterialApp(
          home: Scaffold(
            body: const Text('Principal'),
            drawer: Drawer(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => confirmLogout(context, fromDrawer: true),
                  child: const Text('Encerrar'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Encerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(auth.logouts, 0);
    expect(scaffold.isDrawerOpen, isTrue);
    await tester.tap(find.text('Encerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sair'));
    await tester.tap(find.text('Sair'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
    expect(scaffold.isDrawerOpen, isFalse);
    expect(find.text('Principal'), findsOneWidget);
  });
}
