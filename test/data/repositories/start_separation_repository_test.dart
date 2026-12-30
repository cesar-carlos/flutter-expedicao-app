import 'dart:convert';

import 'package:data7_expedicao/data/repositories/start_separation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/socket_response.dart';

void main() {
  late _Socket socket;
  setUp(() => socket = _Socket());
  Future<int> start({bool authorized = true}) => StartSeparationRepository(
    socket: socket,
  ).start(company: 1, document: 100, user: 2, sector: 7, validateAccess: () async => authorized);

  test('should send one start command and require a matching receipt', () async {
    expect(await start(), 55);
    expect(socket.channels, ['test separacao.iniciar']);
    expect(socket.envelope, {
      'Session': 'test',
      'ResponseIn': isNotEmpty,
      'Mutation': [
        {'CodEmpresa': 1, 'CodSepararEstoque': 100, 'CodUsuario': 2, 'CodSetorEstoque': 7},
      ],
    });
  });
  test('should reject a switched operator before sending', () async {
    await expectLater(start(authorized: false), throwsA(anything));
    expect(socket.channels, isEmpty);
  });
  test('should reject diverging receipts without fallback or retry', () async {
    for (final change in <Map<String, dynamic>>[
      {'CodUsuario': 3},
      {'CodSetorEstoque': 8},
      {'CodSepararEstoque': 101},
      {'CodCarrinhoPercurso': '55'},
      {'CodCarrinhoPercurso': 0},
      {'Situacao': 'AGUARDANDO'},
      {'extra': true},
    ]) {
      socket.change = change;
      await expectLater(start(), throwsFormatException);
    }
    expect(socket.channels, List.filled(7, 'test separacao.iniciar'));
  });
}

class _Socket {
  final id = 'test';
  final channels = <String>[];
  Map<String, dynamic> change = {};
  late Map<String, dynamic> envelope;
  late void Function(dynamic) respond;
  void on(String event, void Function(dynamic) callback) => respond = callback;
  void off(String event) {}
  void emit(String channel, String payload) {
    channels.add(channel);
    envelope = jsonDecode(payload) as Map<String, dynamic>;
    respond({
      ...responseIdentifiers(envelope),
      'Mutation': [
        {
          'CodEmpresa': 1,
          'CodSepararEstoque': 100,
          'CodUsuario': 2,
          'CodSetorEstoque': 7,
          'CodCarrinhoPercurso': 55,
          'Situacao': 'SEPARANDO',
          ...change,
        },
      ],
    });
  }
}
