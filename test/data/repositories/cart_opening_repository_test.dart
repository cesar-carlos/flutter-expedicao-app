import 'dart:convert';

import 'package:data7_expedicao/data/repositories/cart_opening_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Socket {
  String id = 'one';
  final requests = <Map<String, dynamic>>[];
  final events = <String>[];
  final callbacks = <String, void Function(dynamic)>{};
  final version = 'FA09' * 16;
  final String mode;
  _Socket(this.mode);
  void on(String event, void Function(dynamic) callback) => callbacks[event] = callback;
  void off(String event) => callbacks.remove(event);
  void emit(String event, String raw) {
    events.add(event);
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    requests.add(payload);
    final reply = callbacks[payload['ResponseIn']]!;
    if (event.endsWith('.contexto')) {
      if (mode == 'disconnect') id = 'two';
      reply({
        'Data': [
          {
            'CodEmpresa': 1,
            'CodCarrinho': mode == 'identity' ? 99 : 3,
            'VersaoCarrinho': switch (mode) {
              'lower' => version.toLowerCase(),
              'short' => 'A',
              'space' => ' $version',
              _ => version,
            },
          },
        ],
      });
      return;
    }
    final receipt = {
      'CodEmpresa': 1,
      'CodCarrinho': 3,
      'CodSepararEstoque': 2,
      'CodCarrinhoPercurso': mode == 'route' ? 5 : 4,
      'ItemCarrinhoPercurso': switch (mode) {
        'zero' => '00000',
        'numeric' => 1,
        _ => '00009',
      },
      'Situacao': mode == 'status' ? 'SEPARADO' : 'SEPARANDO',
      if (mode == 'extra') 'CodUsuario': 5,
    };
    reply({
      'Mutation': [receipt, if (mode == 'duplicate') receipt],
    });
  }
}

void main() {
  Future<String> open(_Socket socket) =>
      CartOpeningRepository(socket: socket).open(company: 1, document: 2, cart: 3, route: 4, user: 5);
  test('contexto e abertura enviam apenas as chaves contratadas e preservam a versão', () async {
    final socket = _Socket('');
    expect(await open(socket), '00009');
    expect(socket.events, ['one separacao.carrinho.contexto', 'one separacao.carrinho.abrir']);
    expect(socket.requests.first.keys, unorderedEquals(['Session', 'ResponseIn', 'Where']));
    expect(socket.requests.first['Where'], [
      {'key': 'CodEmpresa', 'value': 1},
      {'key': 'CodCarrinho', 'value': 3},
    ]);
    expect(socket.requests.last.keys, unorderedEquals(['Session', 'ResponseIn', 'Mutation']));
    expect(socket.requests.last['Mutation'], [
      {
        'CodEmpresa': 1,
        'CodSepararEstoque': 2,
        'CodCarrinho': 3,
        'CodCarrinhoPercurso': 4,
        'CodUsuario': 5,
        'VersaoCarrinho': socket.version,
      },
    ]);
    expect(socket.callbacks, isEmpty);
  });
  for (final mode in ['identity', 'lower', 'short', 'space', 'disconnect']) {
    test('não emite abertura se o contexto é inválido ou a conexão mudou ($mode)', () async {
      final socket = _Socket(mode);
      await expectLater(open(socket), throwsA(anything));
      expect(socket.events, ['one separacao.carrinho.contexto']);
      expect(socket.callbacks, isEmpty);
    });
  }
  for (final mode in ['route', 'zero', 'numeric', 'status', 'extra', 'duplicate']) {
    test('recusa recibo divergente sem repetir comando ($mode)', () async {
      final socket = _Socket(mode);
      await expectLater(open(socket), throwsA(anything));
      expect(socket.events, ['one separacao.carrinho.contexto', 'one separacao.carrinho.abrir']);
      expect(socket.callbacks, isEmpty);
    });
  }
}
