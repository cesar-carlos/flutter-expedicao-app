import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

void main() {
  testWidgets('should close only the wait when its owner disposes under another dialog', (tester) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final wait = DialogHandle();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: visible,
            builder: (_, show, _) => show ? _Owner(wait) : const Text('Lista'),
          ),
        ),
      ),
    );
    final context = tester.element(find.text('Abrir'));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Aguarde'), findsOneWidget);
    final notice = DialogHandle();
    unawaited(notice.show(context, (_) => const AlertDialog(title: Text('Aviso')), notice: true));
    await tester.pumpAndSettle();

    visible.value = false;
    await tester.pumpAndSettle();
    wait.close();
    expect(find.text('Aviso').hitTestable(), findsOneWidget);
    expect(find.text('Aguarde'), findsNothing);
    notice.close();
    await tester.pumpAndSettle();
    expect(find.text('Lista'), findsOneWidget);
  });

  testWidgets('should ignore stale callbacks when a new dialog covers the original', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Lista'))));
    final context = tester.element(find.text('Lista'));
    unawaited(
      DialogRoutes.show<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Local')),
      ),
    );
    await tester.pumpAndSettle();
    final local = tester.element(find.text('Local'));
    final session = DialogHandle();
    unawaited(session.show(context, (_) => const AlertDialog(title: Text('Sessão')), notice: true));
    await tester.pumpAndSettle();

    expect(DialogRoutes.close(local), isFalse);
    expect(find.text('Sessão').hitTestable(), findsOneWidget);
    session.close();
    await tester.pumpAndSettle();
    expect(DialogRoutes.close(local), isTrue);
    expect(DialogRoutes.close(local), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Lista'), findsOneWidget);
  });

  testWidgets('should close the wait before its first frame without popping the next route', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Lista'))));
    final context = tester.element(find.text('Lista'));
    final handle = DialogHandle();
    unawaited(handle.show(context, (_) => const Text('Aguarde')));
    handle.close();
    unawaited(handle.show(context, (_) => const AlertDialog(title: Text('Próximo'))));
    await tester.pumpAndSettle();
    expect(find.text('Próximo'), findsOneWidget);
    handle.close();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}

class _Owner extends StatefulWidget {
  final DialogHandle wait;
  const _Owner(this.wait);

  @override
  State<_Owner> createState() => _OwnerState();
}

class _OwnerState extends State<_Owner> {
  @override
  void dispose() {
    widget.wait.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => widget.wait.show(context, (_) => const AlertDialog(title: Text('Aguarde'))),
    child: const Text('Abrir'),
  );
}
