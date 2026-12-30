import 'dart:convert';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import '../../support/socket_response.dart';

class ShortageSocket {
  String id = 'socket-id';
  final listeners = <String, Function>{};
  Map<String, dynamic> response;
  Map<String, dynamic>? sent;
  String? event;
  ShortageSocket(this.response);
  void on(String event, Function callback) {
    listeners[event] = callback;
  }

  void off(String event) {
    listeners.remove(event);
  }

  void emit(String event, String payload) {
    this.event = event;
    sent = jsonDecode(payload) as Map<String, dynamic>;
    listeners[sent!['ResponseIn']]!(jsonEncode({...responseIdentifiers(sent!), ...response}));
  }
}

Map<String, dynamic> contextRow() => {
  'CodEmpresa': 1,
  'CodSepararEstoque': 20,
  'Item': '00001',
  'Revisao': 'a' * 64,
  'CodProduto': 10,
  'CodUnidadeMedida': 'UN',
  'Local': 1,
  'Demanda': '10.0000',
  'Fisico': '7.0000',
  'Falta': '0.0000',
};

void main() {
  for (final action in ['registro', 'correcao']) {
    test('resolve $action pelo comando original sem executar a falta', () async {
      final keys = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 20,
        'Item': '00001',
        'Operacao': '10000000-0000-4000-8000-000000000001',
      };
      final command = StockShortageCommand('separacao.falta.$action', {
        ...keys,
        'SessionId': 'original',
        'Total': '1.0000',
      });
      final socket = ShortageSocket({});
      final repo = StockShortageRepository(socket: socket);
      for (final applied in [true, false, 'S']) {
        socket.response = {
          'Mutation': [
            {...keys, 'Aplicada': applied},
          ],
        };
        final decision = await repo.resolve(command);
        expect(decision.getOrNull(), applied is bool ? applied : null);
        expect(socket.event, 'socket-id separacao.falta.$action.resolver');
        expect(socket.sent!['Mutation'], [command.payload]);
        expect(socket.sent!['Session'], socket.id);
      }
    });
  }
  test('distingue bloqueio antes do envio de resposta inválida após emissão', () async {
    final socket = ShortageSocket({});
    final repo = StockShortageRepository(socket: socket);
    final command = StockShortageCommand('separacao.falta.registro', {'CodEmpresa': 1, 'CodSepararEstoque': 20});
    final previous = SocketRequestHelper.prepareMutation;
    final verify = SocketRequestHelper.verifyMutation;
    addTearDown(() {
      SocketRequestHelper.prepareMutation = previous;
      SocketRequestHelper.verifyMutation = verify;
    });
    SocketRequestHelper.prepareMutation = (_, _) => () {};
    SocketRequestHelper.verifyMutation = (_, _) async => false;
    expect((await repo.execute(command)).exceptionOrNull(), isA<StockShortageNotSent>());
    expect(socket.sent, isNull);
    SocketRequestHelper.verifyMutation = (_, _) async => true;
    final result = await repo.execute(command);
    expect(result.isError(), isTrue);
    expect(result.exceptionOrNull(), isNot(isA<StockShortageNotSent>()));
    expect(socket.sent, isNotNull);
  });
  for (final reason in [null, 'Observação salva\nOutra linha', 42]) {
    test('valida e preserva motivo retornado: $reason', () async {
      final repo = StockShortageRepository(
        socket: ShortageSocket({
          'Data': [
            {
              ...contextRow(),
              'Motivo': reason,
              'Ocorrencia': '10000000-0000-4000-8000-000000000001',
              'ItemMarca': '00009',
              'CodCarrinho': 5,
              'CodCarrinhoPercurso': 6,
              'ItemCarrinhoPercurso': '00001',
            },
          ],
        }),
      );
      final result = await repo.context(StockShortageLine(1, 20, '00001'), user: 2, sector: 0, correction: true);
      if (reason is int) {
        expect(result.isError(), isTrue);
      } else {
        expect(result.getOrThrow().reason, reason);
      }
    });
  }
  test('should send exactly five equality filters without pagination and clean listener', () async {
    final socket = ShortageSocket({
      'Data': [contextRow()],
    });
    final result = await StockShortageRepository(
      socket: socket,
    ).context(StockShortageLine(1, 20, '00001'), user: 2, sector: 0, correction: false);
    expect(result.isSuccess(), isTrue);
    expect(socket.sent!['Where'], hasLength(5));
    expect(socket.sent!.containsKey('Pagination'), isFalse);
    expect(socket.sent!.containsKey('OrderBy'), isFalse);
    expect(socket.event, 'socket-id separacao.falta.contexto');
    expect(socket.listeners, isEmpty);
  });
  for (final rows in [
    [],
    [contextRow(), contextRow()],
    [
      {...contextRow(), 'Item': '00002'},
    ],
    [
      {...contextRow(), 'Fisico': null},
    ],
  ]) {
    test('should reject malformed or unrelated context $rows', () async {
      final repo = StockShortageRepository(socket: ShortageSocket({'Data': rows}));
      expect(
        (await repo.context(StockShortageLine(1, 20, '00001'), user: 2, sector: 0, correction: false)).isError(),
        isTrue,
      );
    });
  }
  test('F9 não emite confirmação preparada antes da troca de sessão', () async {
    final socket = ShortageSocket({});
    final command = StockShortageCommand('separacao.falta.registro', {'SessionId': 'anterior'});
    final result = await StockShortageRepository(socket: socket).execute(command);
    expect(result.exceptionOrNull(), isA<StockShortageNotSent>());
    expect(socket.sent, isNull);
  });
  test('should preserve business error identifier', () async {
    final repo = StockShortageRepository(
      socket: ShortageSocket({
        'Error': ['[50092] Revisao alterada.'],
      }),
    );
    final result = await repo.execute(StockShortageCommand('separacao.falta.registro', {}));
    expect((result.exceptionOrNull() as AppFailure).code, '50092');
  });
  test('should reject success for a different operation', () async {
    final repo = StockShortageRepository(
      socket: ShortageSocket({
        'Mutation': [
          {...contextRow(), 'Operacao': 'other'},
        ],
      }),
    );
    final result = await repo.execute(
      StockShortageCommand('separacao.falta.registro', {
        'CodEmpresa': 1,
        'CodSepararEstoque': 20,
        'Item': '00001',
        'Operacao': 'requested',
      }),
    );
    expect(result.isError(), isTrue);
  });
}
