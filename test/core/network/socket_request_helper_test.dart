import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';

class _Socket {
  final id = 'sessao';
  var sent = false;
  void on(String event, Function callback) {}
  void off(String event) {}
  void emit(String event, String raw) {
    sent = true;
  }
}

/// Testes para SocketRequestHelper.
///
/// Como o helper usa `SocketConfig.instance` (singleton estatico) para
/// emit/on/off, testar a integracao completa requer mockar SocketConfig
/// — fora do escopo destes testes unitarios. Aqui cobrimos os helpers
/// publicos `decodeResponse`, `extractDataList`, `extractMutationList`
/// e `parseItems` que encapsulam o parse do envelope. Item inválido
/// falha a consulta inteira.
void main() {
  for (final action in ['salvar', 'cancelar']) {
    test('8 MiB considera escapes do JSON e UTF-8 antes de marcar envio de $action', () async {
      final socket = _Socket();
      var marked = false;
      await expectLater(
        SocketRequestHelper.mutation(
          socket: socket,
          baseEvent: 'separacao.carrinho.$action',
          entityJson: {
            action == 'salvar' ? 'Itens' : 'Quebras': ['á"' * (2 * 1024 * 1024)],
          },
          singleElementList: true,
          beforeEmit: () {
            marked = true;
          },
          fromJson: (row) => row,
          timeout: const Duration(milliseconds: 50),
        ),
        throwsA(isA<DataError>().having((e) => e.code, 'code', 'CART_TOO_LARGE')),
      );
      expect(marked, isFalse);
      expect(socket.sent, isFalse);
    });
  }
  group('SocketRequestHelper.decodeResponse', () {
    test('decodifica JSON String em Map<String, dynamic>', () {
      final result = SocketRequestHelper.decodeResponse('{"Data":[1,2,3],"Error":null}');
      expect(result['Data'], equals([1, 2, 3]));
      expect(result['Error'], isNull);
    });

    test('aceita Map ja decodificado e converte para Map<String, dynamic>', () {
      final input = <String, dynamic>{'Mutation': [], 'Error': null};
      final result = SocketRequestHelper.decodeResponse(input);
      expect(result, equals(input));
    });

    test('aceita Map<dynamic, dynamic> e converte', () {
      // Alguns transports do socket.io entregam Map<dynamic, dynamic>.
      final input = <dynamic, dynamic>{'Data': [], 'foo': 'bar'};
      final result = SocketRequestHelper.decodeResponse(input);
      expect(result, isA<Map<String, dynamic>>());
      expect(result['foo'], equals('bar'));
    });

    test('lanca FormatException se JSON String nao for objeto', () {
      expect(() => SocketRequestHelper.decodeResponse('[1,2,3]'), throwsA(isA<FormatException>()));
      expect(() => SocketRequestHelper.decodeResponse('"plain string"'), throwsA(isA<FormatException>()));
    });

    test('lanca FormatException se receiver nao for String nem Map', () {
      expect(() => SocketRequestHelper.decodeResponse(123), throwsA(isA<FormatException>()));
      expect(() => SocketRequestHelper.decodeResponse(null), throwsA(isA<FormatException>()));
      expect(() => SocketRequestHelper.decodeResponse([1, 2, 3]), throwsA(isA<FormatException>()));
    });

    test('lanca FormatException em JSON malformado', () {
      expect(() => SocketRequestHelper.decodeResponse('{invalid json}'), throwsA(isA<FormatException>()));
    });

    test('decodeResponseAsync decodifica JSON grande sem bloquear o teste', () async {
      final payload = '{"Data":[${List.filled(1500, '{"A":1}').join(',')}],"Error":null}';

      final result = await SocketRequestHelper.decodeResponseAsync(payload);

      expect(result['Data'], isA<List<dynamic>>());
      expect((result['Data'] as List<dynamic>).length, 1500);
    });
  });

  group('SocketRequestHelper.extractDataList', () {
    test('should reject missing or null Data instead of reporting success', () {
      for (final payload in [
        <String, dynamic>{},
        {'Data': null},
      ]) {
        expect(() => SocketRequestHelper.extractDataList(payload), throwsFormatException);
      }
    });
    test('should accept an explicit empty Data list', () {
      expect(SocketRequestHelper.extractDataList({'Data': []}), isEmpty);
    });

    test('retorna lista do campo "Data"', () {
      final list = SocketRequestHelper.extractDataList({
        'Data': [
          {'a': 1},
          {'b': 2},
        ],
      });
      expect(list.length, equals(2));
      expect(list.first['a'], equals(1));
    });

    test('lanca FormatException quando "Data" nao e List', () {
      expect(() => SocketRequestHelper.extractDataList({'Data': 'not a list'}), throwsA(isA<FormatException>()));
      expect(
        () => SocketRequestHelper.extractDataList({
          'Data': {'k': 'v'},
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('SocketRequestHelper.extractMutationList', () {
    test('should reject missing or null Mutation instead of reporting success', () {
      for (final payload in [
        <String, dynamic>{},
        {'Mutation': null},
      ]) {
        expect(() => SocketRequestHelper.extractMutationList(payload), throwsFormatException);
      }
    });
    test('should accept an explicit empty Mutation list', () {
      expect(SocketRequestHelper.extractMutationList({'Mutation': []}), isEmpty);
    });

    test('retorna lista do campo "Mutation"', () {
      final list = SocketRequestHelper.extractMutationList({
        'Mutation': [
          {'a': 1},
        ],
      });
      expect(list.length, equals(1));
    });

    test('lanca FormatException quando "Mutation" nao e List', () {
      expect(() => SocketRequestHelper.extractMutationList({'Mutation': 42}), throwsA(isA<FormatException>()));
    });
  });

  group('SocketRequestHelper.parseItems', () {
    test('parseia todos os items validos', () {
      final input = [
        {'name': 'A'},
        {'name': 'B'},
        {'name': 'C'},
      ];
      final result = SocketRequestHelper.parseItems<String>(input, (m) => m['name'] as String);
      expect(result, equals(['A', 'B', 'C']));
    });

    test('lanca DataError quando item nao e Map', () {
      final input = [
        {'name': 'A'},
        'not a map',
      ];
      expect(
        () => SocketRequestHelper.parseItems<String>(input, (m) => m['name'] as String),
        throwsA(isA<DataError>().having((error) => error.message, 'message', contains('item 2 não pôde ser lido'))),
      );
    });

    test('lanca DataError quando fromJson falha', () {
      final input = [
        {'name': 'A'},
        {'wrong_key': 'X'},
      ];
      expect(
        () => SocketRequestHelper.parseItems<String>(input, (m) => m['name'] as String),
        throwsA(isA<DataError>().having((error) => error.message, 'message', contains('item 2 não pôde ser lido'))),
      );
    });

    test('retorna lista vazia para input vazio', () {
      final result = SocketRequestHelper.parseItems<String>(const [], (m) => m['name'] as String);
      expect(result, isEmpty);
    });

    test('parseItemsAsync devolve o mesmo resultado cedendo frames', () async {
      final input = List<Map<String, String>>.generate(SocketRequestHelper.parseYieldEvery + 5, (i) => {'name': '$i'});

      final result = await SocketRequestHelper.parseItemsAsync<String>(input, (m) => m['name'] as String);

      expect(result, List<String>.generate(input.length, (i) => '$i'));
    });

    test('aceita Map<dynamic, dynamic> e converte', () {
      // Cenario real: alguns servidores retornam Map<dynamic, dynamic>.
      final input = <dynamic>[
        <dynamic, dynamic>{'name': 'A'},
      ];
      final result = SocketRequestHelper.parseItems<String>(input, (m) => m['name'] as String);
      expect(result, equals(['A']));
    });
  });

  group('SocketRequestHelper.dataErrorFromResponse', () {
    test('retorna null quando Error e vazio', () {
      expect(SocketRequestHelper.dataErrorFromResponse({'Error': null}), isNull);
      expect(SocketRequestHelper.dataErrorFromResponse({'Error': <String>[]}), isNull);
    });

    test('usa a primeira linha de Error e o identificador como code', () {
      final error = SocketRequestHelper.dataErrorFromResponse({
        'Error': ['[50014] Carrinho em uso'],
        'Code': 'BUSINESS_RULE_VIOLATION',
      });

      expect(error, isA<DataError>());
      expect(error!.message, '[50014] Carrinho em uso');
      expect(error.code, '50014');
    });
  });

  group('SocketRequestHelper.defaultTimeout', () {
    test('e 30 segundos', () {
      expect(SocketRequestHelper.defaultTimeout, equals(const Duration(seconds: 30)));
    });
  });

  group('SocketRequestHelper.ensureTrafficAllowed', () {
    tearDown(SocketConfig.reset);

    test('should reject queries after the server paused traffic', () {
      SocketConfig.pauseForServerDisconnect();

      expect(
        SocketRequestHelper.ensureTrafficAllowed,
        throwsA(isA<DataError>().having((error) => error.message, 'message', SocketConfig.sessionEndedMessage)),
      );
    });

    test('should allow queries when traffic is not paused', () {
      expect(SocketRequestHelper.ensureTrafficAllowed, returnsNormally);
    });
  });
}
