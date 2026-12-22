import 'package:dio/dio.dart';
import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/data/services/user_system_api_service.dart';
import 'package:data7_expedicao/data/repositories/user_system_repository_impl.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_api_exception.dart';
import '../../mocks/user_system_model_mock.dart';

class _Api extends UserSystemApiService {
  Object? body = {'data': <Object>[]};
  UserApiException? failure;
  Map<String, dynamic>? query;
  final headers = Headers();
  String? proof;
  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters, Options? options}) async {
    expect(path, '/usuarios');
    query = queryParameters;
    proof = options?.headers?['X-Fila-Refresh'] as String?;
    if (failure != null) throw failure!;
    return Response(
      requestOptions: RequestOptions(path: path),
      headers: headers,
      data: body,
      statusCode: 200,
    );
  }
}

void main() {
  for (final (key, value) in <(String, Object?)>[
    ('CodEmpresa', null),
    ('CodEmpresa', 0),
    ('CodEmpresa', 1.5),
    ('CodSetorEstoque', '2'),
    ('CodSetorConferencia', -1),
    ('CodSetorArmazenagem', 1.5),
    ('ExpedicaoObrigaEscanearPrateleira', null),
    ('EditaCarrinhoOutroUsuario', true),
    ('SalvaCarrinhoOutroUsuario', 'sim'),
    ('VisualizaTodasSeparacoes', 's'),
  ]) {
    test('should reject an invalid operator profile for $key = $value', () async {
      final api = _Api()
        ..body = {
          'data': {...createTestUserSystem().toMap(), key: value},
        };
      await expectLater(
        api.getUserById(1),
        throwsA(isA<UserApiException>().having((e) => e.code, 'code', 'INVALID_RESPONSE')),
      );
    });
  }

  test('should preserve a zero or absent stock sector without reusing previous grants', () async {
    final api = _Api();
    final repo = UserSystemRepositoryImpl(apiService: api);
    for (final sector in [7, 0, null]) {
      api.body = {
        'data': {
          ...createTestUserSystem().toMap(),
          'CodSetorEstoque': sector,
          'EditaCarrinhoOutroUsuario': sector == 7 ? 'S' : 'N',
        },
      };
      final user = await repo.getUserById(1, codEmpresa: 1);
      expect(user?.codSetorEstoque, sector);
      expect(user?.editaCarrinhoOutroUsuario, sector == 7 ? Situation.ativo : Situation.inativo);
    }
  });

  test('a signed refresh needs confirmation and binds the company and user', () async {
    QueueOperator.bind(12, '00000000-0000-4000-8000-000000000001.${'01' * 32}', user: 5);
    addTearDown(QueueOperator.clear);
    final api = _Api()
      ..body = {
        'data': {...createTestUserSystem().toMap(), 'CodUsuario': 5, 'CodEmpresa': 2},
      };
    await expectLater(api.getUserById(5, codEmpresa: 2, refreshQueue: true), throwsA(isA<UserApiException>()));
    expect(
      api.proof,
      '00000000-0000-4000-8000-000000000001.a531b34eb511daa7089cc8a33e04ac24d380cef7169f449e030b3747f04bfe5e',
    );
    api.headers.set('X-Fila-Refresh', 'ok');
    expect((await api.getUserById(5, codEmpresa: 2, refreshQueue: true))?.codEmpresa, 2);
  });

  test('an operator from another company cannot be accepted', () async {
    final user = createTestUserSystem();
    final api = _Api()
      ..body = {
        'data': {...user.toMap(), 'CodEmpresa': 2},
      };
    await expectLater(api.getUserById(user.codUsuario, codEmpresa: 1), throwsA(isA<UserApiException>()));
    expect(api.query, {'CodUsuario': user.codUsuario, 'CodEmpresa': 1});
    expect((await api.getUserById(user.codUsuario, codEmpresa: 2))?.codEmpresa, 2);
  });

  test('should return the requested user when the response is valid', () async {
    final user = createTestUserSystem();
    final api = _Api()..body = {'data': user.toMap()};
    expect((await api.getUserById(user.codUsuario))!.codUsuario, user.codUsuario);
    expect(api.query, {'CodUsuario': user.codUsuario});
  });

  for (final body in <Object?>[
    null,
    {},
    {'data': null},
    {'data': []},
    'invalid',
  ]) {
    test('should reject malformed user response $body instead of returning not found', () async {
      final api = _Api()..body = body;
      await expectLater(
        api.getUserById(1),
        throwsA(
          isA<UserApiException>()
              .having((e) => e.code, 'code', 'INVALID_RESPONSE')
              .having((e) => e.statusCode, 'statusCode', 200),
        ),
      );
    });
  }

  test('should preserve parsing failure when user fields are invalid', () async {
    final api = _Api()..body = {'data': <String, dynamic>{}};
    await expectLater(
      api.getUserById(1),
      throwsA(
        isA<UserApiException>()
            .having((e) => e.code, 'code', 'INVALID_RESPONSE')
            .having((e) => e.originalException, 'cause', isNotNull),
      ),
    );
  });

  test('should return null only when the server reports not found', () async {
    final api = _Api()..failure = UserApiException('Não encontrado', statusCode: 404);
    expect(await api.getUserById(1), isNull);
  });

  test('should preserve server errors other than not found', () async {
    final failure = UserApiException('Indisponível', statusCode: 503);
    final api = _Api()..failure = failure;
    await expectLater(api.getUserById(1), throwsA(same(failure)));
  });

  test('should send the documented name without changing other filters or pagination', () async {
    final api = _Api();
    await api.searchUsersByName(
      'Joao',
      codEmpresa: 7,
      apenasAtivos: Situation.inativo,
      pagination: Pagination.create(limit: 20, offset: 40, page: 3),
    );
    expect(api.query, {'NomeUsuario': 'Joao', 'CodEmpresa': 7, 'Ativo': 'N', 'Limit': 20, 'Offset': 40, 'Page': 3});
  });

  test('should preserve valid users and report partial data through the repository', () async {
    final user = createTestUserSystem();
    final api = _Api()
      ..body = {
        'data': [user.toMap(), null],
        'total': 2,
      };
    final page = await UserSystemRepositoryImpl(apiService: api).getUsers();
    expect(page.users.single.codUsuario, user.codUsuario);
    expect(page.invalidItemCount, 1);
    expect(page.isPartial, isTrue);
    expect(page.total, 2);
  });

  test('should discard fractional identities before displaying available profiles', () async {
    final record = createTestUserSystem().toMap();
    final api = _Api()
      ..body = {
        'data': [
          record,
          {...record, 'CodEmpresa': 1.5},
          {...record, 'CodUsuario': 1.1},
        ],
      };
    final page = await api.getUsers();
    expect(page.users, hasLength(1));
    expect(page.invalidItemCount, 2);
  });

  test('should fail clearly when every received user is invalid', () async {
    final api = _Api()
      ..body = {
        'data': [null, 'invalid'],
      };
    await expectLater(
      api.getUsers(),
      throwsA(isA<UserApiException>().having((e) => e.message, 'message', contains('registros inválidos'))),
    );
  });

  test('should treat an empty valid list as success', () async {
    final page = await _Api().getUsers();
    expect(page.success, isTrue);
    expect(page.isPartial, isFalse);
    expect(page.users, isEmpty);
  });
}
