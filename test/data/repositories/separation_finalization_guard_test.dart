import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_ready_gate.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/data/repositories/expedition_cart_route_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/separate_repository_impl.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../mocks/separate_model_mock.dart';

void main() {
  final documents = SeparateRepositoryImpl();
  final routes = ExpeditionCartRouteRepositoryImpl();
  final route = ExpeditionCartRouteModel(
    codEmpresa: 1,
    codCarrinhoPercurso: 2,
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 3,
    situacao: ExpeditionCartSituation.emSeparacao,
    dataInicio: DateTime(2026),
    horaInicio: '08:00:00',
  );
  final blocked = throwsA(
    isA<DataError>()
        .having((e) => e.code, 'code', 'SEPARATION_FINALIZATION_REQUIRED')
        .having((e) => e.message, 'message', contains('separacao.finalizar')),
  );
  var connections = 0;
  setUp(() {
    connections = 0;
    final original = SocketRequestHelper.readyGate;
    addTearDown(() => SocketRequestHelper.readyGate = original);
    SocketRequestHelper.readyGate = SocketReadyGate(
      isConnected: () => false,
      sessionId: () => null,
      connect: ({required Duration timeout}) async {
        connections++;
        throw StateError('Socket isolado');
      },
    );
  });

  for (final status in ['SEPARADO', 'SEPARADO PARCIAL', 'PENDENCIA ESTOQUE']) {
    for (final origin in [ExpeditionOrigem.orcamentoBalcao, ExpeditionOrigem.compraMercadoria]) {
      test('documento ${origin.code} bloqueia insert e update em $status antes do socket', () async {
        final doc = createTestSeparate().copyWith(origem: origin, situacao: ExpeditionSituation.fromCode(status)!);
        await expectLater(documents.insert(doc), blocked);
        await expectLater(documents.update(doc), blocked);
        expect(connections, 0);
      });
    }
    test('percurso SE bloqueia insert e update em $status antes do socket', () async {
      final closed = route.copyWith(situacao: ExpeditionCartSituation.fromCode(status)!);
      await expectLater(routes.insert(closed), blocked);
      await expectLater(routes.update(closed), blocked);
      expect(connections, 0);
    });
  }

  test('início, percurso de outra origem e etapas posteriores passam pela validação local', () async {
    final offline = throwsA(
      isA<DataError>().having((e) => e.message, 'message', SocketRequestHelper.disconnectedMessage),
    );
    await expectLater(documents.insert(createTestSeparate()), offline);
    await expectLater(
      documents.update(createTestSeparate().copyWith(situacao: ExpeditionSituation.separando)),
      offline,
    );
    await expectLater(routes.insert(route), offline);
    await expectLater(
      routes.update(
        route.copyWith(origem: ExpeditionOrigem.conferenciaMercadoria, situacao: ExpeditionCartSituation.separado),
      ),
      offline,
    );
    await expectLater(routes.update(route.copyWith(situacao: ExpeditionCartSituation.finalizada)), offline);
    expect(connections, 5);
  });
}
