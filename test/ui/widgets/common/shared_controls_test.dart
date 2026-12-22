import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/coordinators/separation_print_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/connection_status.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_icon_button.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/ui/widgets/common/title_with_connection_status.dart';
import 'package:data7_expedicao/ui/widgets/separation/print_ticket_feedback.dart';

class _Document extends Fake implements SeparateConsultationModel {
  @override
  int get codEmpresa => 7;
  @override
  int get codSepararEstoque => 91;
}

class _Printer extends Fake implements SeparationPrintCoordinator {
  final calls = <(int, int)>[];
  @override
  Future<PrintTicketResult> printSeparationTicket({required int codEmpresa, required int codSepararEstoque}) async {
    calls.add((codEmpresa, codSepararEstoque));
    return const PrintTicketNoPrinterConfigured();
  }
}

class _Socket extends SocketViewModel {
  @override
  bool get isConnected => connectionState == SocketConnectionState.connected;
  int reconnects = 0;
  @override
  Future<void> reconnectAfterServerEnd() async {
    reconnects++;
  }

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
  testWidgets('should pass the selected document to the shared printing flow and offer configuration', (tester) async {
    final printer = _Printer();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Pedido'))));
    await printSeparation(tester.element(find.text('Pedido')), printer, _Document());
    await tester.pumpAndSettle();
    expect(printer.calls, [(7, 91)]);
    expect(find.text('Configurar'), findsOneWidget);
  });
  testWidgets('should keep the same filter action and show the badge only when active', (tester) async {
    int calls = 0;
    for (final active in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FilterIconButton(
              active: active,
              onPressed: () {
                calls++;
              },
              tooltip: 'Filtros',
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.filter_alt), findsOneWidget);
      expect(
        find.descendant(of: find.byType(FilterIconButton), matching: find.byType(Positioned)),
        active ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.byTooltip('Filtros'));
    }
    expect(calls, 2);
  });
  testWidgets('should disable the socket action while reconnecting and prioritize an ended session', (tester) async {
    final socket = _Socket();
    addTearDown(socket.dispose);
    socket.update(SocketConnectionState.reconnecting);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider<SocketViewModel>.value(value: socket, child: const SocketConnectionButton()),
        ),
      ),
    );
    expect(socket.statusColor, AppColors.warning);
    expect(
      tester.widget<ElevatedButton>(find.byWidgetPredicate((widget) => widget is ElevatedButton)).onPressed,
      isNull,
    );
    socket.update(SocketConnectionState.connected, ended: true);
    await tester.pumpAndSettle();
    expect(socket.statusColor, AppColors.error);
    await tester.tap(find.text('Reconectar'));
    expect(socket.reconnects, 1);
  });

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
