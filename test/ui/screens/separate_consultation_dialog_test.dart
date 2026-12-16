import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/servidor_emergencia_aviso_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/separate_consultation_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/screens/separate_consultation_screen.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_aviso_dialog.dart';

void main() {
  testWidgets('should keep the warning and close only the progress dialog when a query finishes', (tester) async {
    final repository = _Consultations();
    locator.pushNewScope();
    addTearDown(locator.popScope);
    locator.registerSingleton<BasicConsultationRepository<SeparateConsultationModel>>(repository);
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ShipmentSeparateConsultationViewModel()),
          ChangeNotifierProvider<SocketViewModel>(create: (_) => _ConnectedSocket()),
        ],
        child: const MaterialApp(home: SeparateConsultationScreen()),
      ),
    );
    await tester.tap(find.byTooltip('Consultar'));
    await tester.pumpAndSettle();
    final submit = tester.getCenter(find.text('Consultar'));
    await tester.tapAt(submit);
    await tester.tapAt(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.calls, 1);
    expect(find.text('Consultando...'), findsOneWidget);
    unawaited(
      ServidorEmergenciaAvisoDialog.show(
        tester.element(find.byType(SeparateConsultationScreen)),
        const ServidorEmergenciaAvisoModel(
          nivel: 'urgente',
          codigo: 'teste',
          mensagem: 'Aviso de teste',
          acao: 'nenhuma',
          prazoMs: 0,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    repository.result.complete([]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Consultando...'), findsNothing);
    expect(find.text('Entendi').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Consulta realizada com sucesso'), findsOneWidget);
    expect(find.byTooltip('Consultar').hitTestable(), findsOneWidget);
  });
}

class _Consultations implements BasicConsultationRepository<SeparateConsultationModel> {
  final result = Completer<List<SeparateConsultationModel>>();
  int calls = 0;
  @override
  Future<List<SeparateConsultationModel>> selectConsultation(QueryBuilder queryBuilder) {
    calls++;
    return result.future;
  }
}

class _ConnectedSocket extends SocketViewModel {
  @override
  bool get isSessionEndedByServer => false;

  @override
  SocketConnectionState get connectionState => SocketConnectionState.connected;
}
