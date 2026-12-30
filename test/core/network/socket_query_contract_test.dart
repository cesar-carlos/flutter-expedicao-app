import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/data/repositories/expedition_check_item_consultation_repository_impl.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import '../../support/socket_response.dart';

class _Socket {
  int? scanCount;
  String id = 'test-session';
  Map<String, dynamic> response = {'Data': <Object>[]};
  final Map<String, void Function(dynamic)> listeners = {};
  final List<Map<String, dynamic>> requests = [];

  void on(String event, void Function(dynamic) callback) => listeners[event] = callback;
  void off(String event) => listeners.remove(event);
  void emit(String event, dynamic data) {
    final request = jsonDecode(data as String) as Map<String, dynamic>;
    requests.add(request);
    final count = scanCount;
    if (count != null) {
      final page = Uri.splitQueryString(request['Pagination'] as String);
      final offset = int.parse(page['OFFSET']!);
      final limit = int.parse(page['LIMIT']!);
      response = {
        'Data': [
          for (var i = offset; i < offset + limit && i < count; i++) {'Item': (i + 1).toString().padLeft(5, '0')},
        ],
      };
    }
    expect(event, startsWith('$id '));
    listeners[request['ResponseIn']]!(jsonEncode({...responseIdentifiers(request), ...response}));
  }
}

Future<List<Map<String, dynamic>>> _select(_Socket socket, QueryBuilder query, {String event = 'separar.consulta'}) {
  return SocketRequestHelper.select(baseEvent: event, queryBuilder: query, fromJson: (row) => row, socket: socket);
}

void main() {
  for (final event in ['separacao.carrinho.salvar', 'separacao.carrinho.cancelar.resolver', 'separacao.item.bipar']) {
    test('should await the original deadline when only unrelated receipts arrive for $event', () {
      fakeAsync((time) {
        final socket = _Socket()..response = {'Session': null, 'Mutation': []};
        Object? outcome;
        SocketRequestHelper.mutation(
          baseEvent: event,
          entityJson: const {},
          socket: socket,
          fromJson: (row) => row,
        ).then<void>((value) => outcome = value, onError: (Object error) => outcome = error);
        time.elapse(const Duration(seconds: 29));
        expect(outcome, isNull);
        final request = socket.requests.single;
        socket.listeners.values.single({
          ...responseIdentifiers(request),
          'ResponseIn': 'outro',
          'Error': ['[50092] Recusa alheia'],
        });
        time.elapse(const Duration(seconds: 1));
        expect(outcome, isA<DataError>().having((e) => e.message, 'message', contains('Tempo limite')));
        expect(socket.listeners, isEmpty);
        expect(socket.requests, hasLength(1));
      });
    });
  }

  test('should propagate a refusal only from the matching session and request', () async {
    final socket = _Socket()
      ..response = {
        'Error': ['[50092] Releia o carrinho'],
      };
    await expectLater(
      _select(socket, QueryBuilder(), event: 'separacao.carrinho.contexto'),
      throwsA(isA<DataError>().having((e) => e.code, 'code', '50092')),
    );
    expect(socket.listeners, isEmpty);
  });

  test('should discard a response if the session changes while parsing the list', () async {
    final socket = _Socket()
      ..response = {
        'Data': List.filled(25, {'Item': '00001'}),
      };
    await expectLater(
      SocketRequestHelper.select(
        baseEvent: 'separacao.item.select',
        queryBuilder: QueryBuilder(),
        socket: socket,
        fromJson: (row) {
          socket.id = 'reconnected';
          return row;
        },
      ),
      throwsA(isA<DataError>().having((e) => e.message, 'session', SocketRequestHelper.lostConnectionMessage)),
    );
    expect(socket.listeners, isEmpty);
    expect(socket.requests, hasLength(1));
  });

  for (final count in [183, 519, 1501]) {
    test('lê todas as $count leituras em ordem e sem repetir página', () async {
      final socket = _Socket()..scanCount = count;
      final rows = await _select(
        socket,
        QueryBuilder()
            .equals('CodCarrinhoPercurso', 990)
            .equals('ItemCarrinhoPercurso', '00001')
            .allRows(thenBy: ['CodProduto']),
        event: 'separacao.item.consulta',
      );
      expect(rows.map((row) => row['Item']), List.generate(count, (i) => (i + 1).toString().padLeft(5, '0')));
      expect(socket.requests.map((request) => request['Pagination']), [
        for (var offset = 0; offset < count; offset += 200) 'LIMIT=200&OFFSET=$offset&PAGE=${offset ~/ 200 + 1}',
      ]);
      expect(socket.listeners, isEmpty);
    });
  }
  for (final mutation in [false, true]) {
    final field = mutation ? 'Mutation' : 'Data';
    test('should fail incomplete $field responses and remove the response listener', () async {
      for (final response in [
        <String, dynamic>{},
        {field: null},
      ]) {
        final socket = _Socket()..response = response;
        final request = mutation
            ? SocketRequestHelper.mutation<Map<String, dynamic>>(
                baseEvent: 'separacao.item.update',
                entityJson: {'Item': '1'},
                fromJson: (row) => row,
                socket: socket,
              )
            : _select(socket, QueryBuilder());
        await expectLater(request, throwsA(isA<DataError>().having((e) => e.message, 'message', contains(field))));
        expect(socket.listeners, isEmpty);
        expect(socket.requests, hasLength(1));
      }
    });
    test('should accept an explicit empty $field response', () async {
      final socket = _Socket()..response = {field: <Object>[]};
      final result = mutation
          ? await SocketRequestHelper.mutation<Map<String, dynamic>>(
              baseEvent: 'separacao.item.update',
              entityJson: {'Item': '1'},
              fromJson: (row) => row,
              socket: socket,
            )
          : await _select(socket, QueryBuilder());
      expect(result, isEmpty);
      expect(socket.listeners, isEmpty);
    });
  }

  test('should send empty IN and keep other filters unchanged', () async {
    final socket = _Socket();
    await _select(socket, QueryBuilder().equals('CodEmpresa', 1).inList('Item', <String>[]));
    expect(socket.requests.single['Where'], [
      {'key': 'CodEmpresa', 'value': 1},
      {'key': 'Item', 'operator': 'IN', 'value': <String>[]},
    ]);
    expect(socket.listeners, isEmpty);
  });

  for (final allRows in [false, true]) {
    test('should send explicit ordering for ${allRows ? 'all rows' : 'one page'}', () async {
      final socket = _Socket();
      final query = QueryBuilder().orderByDesc('DataEmissao').orderByAsc('CodSepararEstoque');
      if (allRows) {
        query.allRows();
      } else {
        query.paginate(limit: 20, offset: 40, page: 3);
      }
      await _select(socket, query);
      expect(socket.requests.single['OrderBy'], 'order_by=DataEmissao,CodSepararEstoque&order_direction=DESC,ASC');
      expect(socket.requests.single['Pagination'], allRows ? 'LIMIT=200&OFFSET=0&PAGE=1' : 'LIMIT=20&OFFSET=40&PAGE=3');
    });
  }

  test('should omit ordering when none was requested', () async {
    final socket = _Socket();
    await _select(socket, QueryBuilder().equals('CodEmpresa', 1));
    expect(socket.requests.single.containsKey('OrderBy'), isFalse);
  });

  for (final query in [
    QueryBuilder().fieldEquals('Quantidade', 'QuantidadeSeparacao'),
    QueryBuilder().fieldGreaterThan('Quantidade', 'QuantidadeSeparacao'),
    QueryBuilder().fieldLessThan('Quantidade', 'QuantidadeSeparacao'),
  ]) {
    test('should reject ${query.params.single.operator} field comparison before sending', () async {
      final socket = _Socket();
      await expectLater(_select(socket, query), throwsStateError);
      expect(socket.requests, isEmpty);
    });
  }

  test('should preserve literal string comparisons', () async {
    final socket = _Socket();
    await _select(socket, QueryBuilder().equals('NomeProduto', 'Quantidade'));
    expect(socket.requests.single['Where'], [
      {'key': 'NomeProduto', 'value': 'Quantidade'},
    ]);
  });

  for (final event in ['conferir.item.consulta', 'conferencia.item.consulta']) {
    test('should reject missing or invalid cart filters before sending $event', () async {
      for (final query in [
        QueryBuilder(),
        QueryBuilder().equals('CodCarrinho', 0),
        QueryBuilder().equals('CodCarrinho', -1),
        QueryBuilder().equals('CodCarrinho', '5'),
        QueryBuilder().isNull('CodCarrinho'),
        QueryBuilder().greaterThan('CodCarrinho', 5),
        QueryBuilder().fieldEquals('CodCarrinho', 'OutroCarrinho'),
      ]) {
        final socket = _Socket();
        await expectLater(
          _select(socket, query, event: event),
          throwsA(isA<DataError>().having((e) => e.code, 'code', 'INVALID_PAYLOAD')),
        );
        expect(socket.requests, isEmpty);
      }
    });
    test('should accept positive cart equality for $event', () async {
      final socket = _Socket();
      await _select(socket, QueryBuilder().equals('CodCarrinho', 5), event: event);
      expect(socket.requests.single['Where'], [
        {'key': 'CodCarrinho', 'value': 5},
      ]);
    });
  }

  test('should validate the cart when called through the conference repository', () async {
    await expectLater(
      ExpeditionCheckItemConsultationRepositoryImpl().selectConsultation(QueryBuilder()),
      throwsA(isA<DataError>().having((e) => e.code, 'code', 'INVALID_PAYLOAD')),
    );
  });
}
