import 'dart:convert';

import 'package:data7_expedicao/data/repositories/separation_finalization_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/socket_response.dart';

class _Socket {
  String id = 'one';
  final requests = <Map<String, dynamic>>[];
  final events = <String>[];
  final callbacks = <String, void Function(dynamic)>{};
  List<Object> rows = [receipt];

  void on(String event, void Function(dynamic) callback) => callbacks[event] = callback;
  void off(String event) => callbacks.remove(event);
  void emit(String event, String raw) {
    events.add(event);
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    requests.add(payload);
    final reply = callbacks[payload['ResponseIn']]!;
    reply({...responseIdentifiers(payload), (event.endsWith('.recibo') ? 'Data' : 'Mutation'): rows});
  }
}

const command = (company: 1, document: 2, route: 3, user: 4, operation: '1b37ae03-588c-4e79-be98-7de14217b8a5');
const payload = {
  'CodEmpresa': 1,
  'CodSepararEstoque': 2,
  'CodCarrinhoPercurso': 3,
  'CodUsuario': 4,
  'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
};
const receipt = {...payload, 'Situacao': 'SEPARADO PARCIAL'};

void main() {
  late _Socket socket;
  late SeparationFinalizationRepository repository;
  setUp(() {
    socket = _Socket();
    repository = SeparationFinalizationRepository(socket: socket);
  });
  test('F12 envia somente o comando e consulta o recibo por empresa e separação', () async {
    expect((await repository.finish(command, 'one')).status, 'SEPARADO PARCIAL');
    expect((await repository.receipt(1, 2))?.command, command);
    expect(socket.events, ['one separacao.finalizar', 'one separacao.finalizar.recibo']);
    expect(socket.requests.first.keys, unorderedEquals(['Session', 'ResponseIn', 'Mutation']));
    expect(socket.requests.first['Session'], 'one');
    expect(socket.requests.first['Mutation'], [payload]);
    expect(socket.requests.last.keys, unorderedEquals(['Session', 'ResponseIn', 'Where']));
    expect(socket.requests.last['Where'], [
      {'key': 'CodEmpresa', 'value': 1},
      {'key': 'CodSepararEstoque', 'value': 2},
    ]);
    expect(socket.callbacks, isEmpty);
  });
  test('sem recibo não significa confirmação de documento legado', () async {
    socket.rows = [];
    expect(await repository.receipt(1, 2), isNull);
    await expectLater(repository.finish(command, 'one'), throwsA(anything));
    expect(socket.events, hasLength(2));
  });
  test('não envia se a sessão mudou', () async {
    await expectLater(repository.finish(command, 'anterior'), throwsA(anything));
    expect(socket.events, isEmpty);
  });
  for (final rows in [
    [receipt, receipt],
    [
      {...receipt, 'CodEmpresa': 2},
    ],
    [
      {...receipt, 'CodUsuario': '4'},
    ],
    [
      {...receipt, 'Situacao': 'CONFERIDO'},
    ],
    [
      {...receipt, 'Extra': 1},
    ],
    [
      {...receipt, 'Operacao': 'outra'},
    ],
  ]) {
    test('rejeita recibo inválido sem reenvio $rows', () async {
      socket.rows = rows;
      await expectLater(repository.finish(command, 'one'), throwsA(anything));
      await expectLater(repository.receipt(1, 2), throwsA(anything));
      expect(socket.events, ['one separacao.finalizar', 'one separacao.finalizar.recibo']);
    });
  }
}
