import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/domain/models/servidor_emergencia_aviso_model.dart';
import 'package:data7_expedicao/domain/services/i_servidor_emergencia_service.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/servidor_emergencia_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_dialog_manager.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_host.dart';

void main() {
  testWidgets('should keep the next warning when the first is acknowledged above picking', (tester) async {
    final host = await _showPicking(tester);
    host.service.send('Primeiro aviso');
    await tester.pumpAndSettle();
    expect(find.text('Primeiro aviso'), findsOneWidget);
    host.service.send('Segundo aviso');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('Segundo aviso').hitTestable(), findsOneWidget);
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

Future<({_Warnings service, _Session socket})> _showPicking(WidgetTester tester) async {
  final service = _Warnings();
  final socket = _Session();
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

class _Warnings implements IServidorEmergenciaService {
  final events = StreamController<ServidorEmergenciaAvisoModel>.broadcast();
  @override
  Stream<ServidorEmergenciaAvisoModel> get avisos => events.stream;
  @override
  ServidorEmergenciaAvisoModel? lastAviso;
  @override
  void start() {}
  @override
  void stop() {}

  void send(String message) {
    final warning = ServidorEmergenciaAvisoModel(
      nivel: 'urgente',
      codigo: 'teste',
      mensagem: message,
      acao: 'nenhuma',
      prazoMs: 0,
    );
    lastAviso = warning;
    events.add(warning);
  }
}

class _Session extends Fake implements ISocketConnectionPort {
  final reconnected = Completer<void>();
  int attempts = 0;
  VoidCallback? _listener;
  @override
  bool isSessionEndedByServer = false;
  @override
  void addListener(VoidCallback listener) => _listener = listener;
  @override
  void removeListener(VoidCallback listener) => _listener = null;

  void endSession() {
    isSessionEndedByServer = true;
    _listener?.call();
  }

  @override
  Future<void> reconnectAfterServerEnd() async {
    attempts++;
    await reconnected.future;
    isSessionEndedByServer = false;
    _listener?.call();
  }
}
