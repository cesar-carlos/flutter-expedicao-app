import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/presentation/viewmodels/servidor_emergencia_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_dialog_manager.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_host.dart';

import 'emergency_fakes.dart';

void main() {
  testWidgets('mantém a sessão bloqueada na falha e até conectar e consumir os avisos', (tester) async {
    final host = await _showPicking(tester);
    host.socket.failNext = true;
    host.socket.endSession();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reconectar'));
    await tester.pumpAndSettle();
    expect(find.text('Reconectar').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Reconectar'));
    host.service.send('Aviso A');
    host.service.send('Aviso B');
    await tester.pumpAndSettle();
    expect(find.text('Reconectando...'), findsOneWidget);
    expect(host.socket.attempts, 2);
    host.socket.reconnected.complete();
    await tester.pumpAndSettle();
    for (final message in ['Aviso A', 'Aviso B']) {
      expect(find.text(message).hitTestable(), findsOneWidget);
      expect(find.text('Salvar Carrinho').hitTestable(), findsNothing);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Salvar Carrinho').hitTestable(), findsOneWidget);
  });

  testWidgets('should keep the next warning when the first is acknowledged above picking', (tester) async {
    final host = await _showPicking(tester);
    host.service.send('Primeiro aviso');
    await tester.pumpAndSettle();
    expect(find.text('Primeiro aviso'), findsOneWidget);
    host.service.send('Segundo aviso');
    host.service.send('Terceiro aviso');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('Segundo aviso').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();

    expect(find.text('Terceiro aviso').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('Continuar Separando').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Continuar Separando'));
    await tester.pumpAndSettle();
    expect(find.text('Edição').hitTestable(), findsOneWidget);
  });

  testWidgets('should resume the original choice when the session ends during a warning', (tester) async {
    final host = await _showPicking(tester);
    host.service.send('Manutenção');
    await tester.pumpAndSettle();
    host.socket.endSession();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('Reconectar').hitTestable(), findsOneWidget);

    await tester.tap(find.text('Reconectar'));
    await tester.tap(find.text('Reconectar'));
    await tester.pump();
    expect(host.socket.attempts, 1);
    host.socket.reconnected.complete();
    await tester.pumpAndSettle();

    expect(find.text('Sessão encerrada'), findsNothing);
    expect(find.text('Salvar Carrinho').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Salvar Carrinho'));
    await tester.pumpAndSettle();
    expect(find.text('Edição').hitTestable(), findsOneWidget);
  });
}

Future<({TestWarnings service, TestSession socket})> _showPicking(WidgetTester tester) async {
  final service = TestWarnings();
  final socket = TestSession();
  final model = ServidorEmergenciaViewModel(service: service, socket: socket)..initialize();
  final key = GlobalKey<NavigatorState>();
  final focus = FocusNode();
  addTearDown(() async {
    focus.dispose();
    model.dispose();
    await service.events.close();
  });
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: model,
      child: MaterialApp(
        navigatorKey: key,
        builder: (_, child) => ServidorEmergenciaHost(navigatorKey: key, child: child!),
        home: const Scaffold(body: Text('Edição')),
      ),
    ),
  );
  final manager = PickingDialogManager(context: tester.element(find.text('Edição')), scanFocusNode: focus);
  manager.showSaveCartAfterSectorCompletedDialog(7, () {}, () {});
  await tester.pumpAndSettle();
  return (service: service, socket: socket);
}
