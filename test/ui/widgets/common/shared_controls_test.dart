import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/coordinators/separation_print_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/ui/widgets/common/title_with_connection_status.dart';
import 'package:data7_expedicao/ui/widgets/separation/print_ticket_feedback.dart';

class _Socket extends SocketViewModel {
  @override
  SocketConnectionState connectionState = SocketConnectionState.connecting;
  @override
  bool isSessionEndedByServer = false;
  void update(SocketConnectionState state, {bool ended = false}) {
    connectionState = state;
    isSessionEndedByServer = ended;
    notifyListeners();
  }
}

void main() {
  testWidgets('should keep title and bar consistent when reconnecting or signed out', (tester) async {
    final socket = _Socket();
    addTearDown(socket.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<SocketViewModel>.value(
            value: socket,
            child: const Column(
              children: [
                TitleWithConnectionStatus(title: 'Separação'),
                ConnectionStatusBar(),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Conectando...'), findsNWidgets(2));
    socket.update(SocketConnectionState.reconnecting);
    await tester.pump();
    expect(find.text('Reconectando...'), findsNWidgets(2));
    expect(find.byIcon(Icons.wifi_find), findsNWidgets(2));
    socket.update(SocketConnectionState.connected, ended: true);
    await tester.pump();
    expect(find.text('Sessão encerrada'), findsNWidgets(2));
    expect(find.byIcon(Icons.link_off), findsNWidgets(2));
    expect(tester.widget<Icon>(find.byIcon(Icons.link_off).first).color, AppColors.error);
    socket.update(SocketConnectionState.connected);
    await tester.pumpAndSettle();
    expect(find.text('Conectado'), findsNWidgets(2));
  });
  testWidgets('should block all variants when loading and preserve icons and labels', (tester) async {
    var calls = 0;
    void press() {
      calls++;
    }

    Widget controls(bool busy) => MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            CustomSimpleButton(text: 'Salvar', icon: Icons.save, onPressed: press, isLoading: busy),
            CustomSimpleButton(text: 'Avançar', isOutlined: true, onPressed: press, isLoading: busy),
            CustomFlatButton(text: 'Voltar', isOutlined: true, onPressed: press, isLoading: busy),
            LoadingButton(
              text: 'Entrar',
              onPressed: press,
              isLoading: busy,
              loadingSize: null,
              strokeWidth: null,
              loadingColor: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(controls(true));
    expect(find.text('Carregando...'), findsNWidgets(3));
    expect(find.byType(CircularProgressIndicator), findsNWidgets(3));
    final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
    expect(buttons, findsNWidgets(4));
    for (final button in tester.widgetList<ButtonStyleButton>(buttons)) {
      expect(button.onPressed, isNull);
    }
    await tester.pumpWidget(controls(false));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.save), findsOneWidget);
    for (final label in ['Salvar', 'Avançar', 'Voltar', 'Entrar']) {
      await tester.tap(find.text(label));
    }
    expect(calls, 4);
  });
  testWidgets('should preserve the printer shortcut when no printer is configured', (tester) async {
    var calls = 0;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Itens'))));
    showPrintResult(
      ScaffoldMessenger.of(tester.element(find.text('Itens'))),
      const PrintTicketNoPrinterConfigured(),
      configure: () {
        calls++;
      },
    );
    await tester.pumpAndSettle();
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, AppColors.warning);
    await tester.tap(find.text('Configurar'));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });
}
