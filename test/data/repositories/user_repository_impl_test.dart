import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:data7_expedicao/data/services/queue_revocations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/data/repositories/user_repository_impl.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';

void main() {
  group('UserRepositoryImpl', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('offline logout stores only a proof and recovers on the original server', () async {
      final dio = Dio();
      addTearDown(dio.close);
      const proof = {
        'Id': '00000000-0000-4000-8000-000000000001',
        'Mac': '0000000000000000000000000000000000000000000000000000000000000000',
      };
      var requests = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.data, proof);
            expect(options.path, 'http://original.test/fila/revogar');
            handler.resolve(Response(requestOptions: options, statusCode: ++requests == 1 ? 500 : 204));
          },
        ),
      );
      final original = QueueRevocations(dio, 'http://original.test');
      await original.send(proof);
      final storage = await SharedPreferences.getInstance();
      expect(storage.getString(storage.getKeys().single), proof['Mac']);
      await QueueRevocations(dio, 'http://other.test').recover();
      expect(requests, 1);
      await original.recover();
      expect(requests, 2);
      expect(storage.getKeys(), isEmpty);
    });
    test('assina o pedido com o login HTTP e a sessão atual sem expor a chave', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      addTearDown(QueueOperator.clear);
      const id = '00000000-0000-4000-8000-000000000001';
      const obsoleteId = '00000000-0000-4000-8000-000000000002';
      var issued = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path.endsWith('/fila/revogar')) {
              expect(options.data['Id'], anyOf(id, obsoleteId));
              expect(options.data['Mac'], hasLength(64));
              handler.resolve(Response(requestOptions: options, statusCode: 204));
              return;
            }
            expect(options.headers['X-Fila'], '1');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'x-fila': ['${++issued == 1 ? obsoleteId : id}.${'01' * 32}'],
                }),
                data: {
                  'message': 'ok',
                  'user': {'CodLoginApp': 7, 'CodUsuario': 2, 'Nome': 'user', 'Ativo': 'S'},
                },
              ),
            );
          },
        ),
      );
      final repository = UserRepositoryImpl(dio: dio);
      final obsolete = await repository.login('user', '1234');
      final current = await repository.login('user', '1234');
      await expectLater(obsolete.activateSession(), throwsStateError);
      expect(QueueOperator.available(7), isFalse);
      await current.activateSession();
      final sign = QueueOperator.signer(7, {
        'CodEmpresa': 1,
        'CodUsuario': 2,
        'CodSetorEstoque': 3,
        'EstacaoSeparacao': 'ESTAÇÃO',
      });
      expect(sign('socket', 'response'), {
        'Id': id,
        'Mac': 'd6b917e490f46e61d10ef743b3294a7a466703b4dc2a81722d9b8877435689d8',
      });
      expect(sign('socket', 'response'), isNot(sign('reconnected', 'response')));
      await QueueOperator.logout();
      expect(() => sign('socket', 'response'), throwsStateError);
    });
    test('profile photo preserves the current login but a new password invalidates it', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      addTearDown(QueueOperator.clear);
      QueueOperator.bind(7, '00000000-0000-4000-8000-000000000002.${'02' * 32}', user: 2);
      final repo = UserRepositoryImpl(dio: dio);
      final json = {'CodLoginApp': 7, 'CodUsuario': 2, 'Nome': 'user', 'Ativo': 'S'};
      final user = AppUser.fromJson(json);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.data, isNot(contains('Ativo')));
            expect(options.data, isNot(contains('CodUsuario')));
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {'message': 'ok', 'user': json}));
          },
        ),
      );
      await repo.putAppUser(user);
      expect(QueueOperator.available(7), isTrue);
      await repo.putAppUser(user.copyWith(senha: 'nova'));
      expect(QueueOperator.available(7), isFalse);
    });

    test('malformed authenticated response releases its ticket immediately', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      addTearDown(QueueOperator.clear);
      var revoked = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path.endsWith('/fila/revogar')) {
              revoked++;
              handler.resolve(Response(requestOptions: options, statusCode: 204));
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                headers: Headers.fromMap({
                  'x-fila': ['00000000-0000-4000-8000-000000000003.${'01' * 32}'],
                }),
                data: 'invalid',
              ),
            );
          },
        ),
      );
      await expectLater(UserRepositoryImpl(dio: dio).login('user', '1234'), throwsA(isA<UserApiException>()));
      expect(revoked, 1);
      expect(QueueOperator.hasTicket, isFalse);
    });

    test('rejected replacement login cannot reuse the former operator', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      var revoked = 0;
      QueueOperator.bind(
        7,
        '00000000-0000-4000-8000-000000000001.${'02' * 32}',
        revoke: (_) async {
          revoked++;
        },
      );
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(QueueOperator.available(7), isFalse);
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 401),
              ),
            );
          },
        ),
      );
      await expectLater(UserRepositoryImpl(dio: dio).login('other', '1234'), throwsA(isA<UserApiException>()));
      expect(revoked, 1);
      expect(QueueOperator.hasTicket, isFalse);
    });

    test('password checks never replace the ticket and logout discards delayed authentication', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      addTearDown(QueueOperator.clear);
      QueueOperator.bind(8, '00000000-0000-4000-8000-000000000002.${'02' * 32}');
      final repository = UserRepositoryImpl(dio: dio);
      var calls = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (++calls == 1) {
              expect(options.headers.containsKey('X-Fila'), isFalse);
            } else {
              QueueOperator.clear();
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'message': 'ok',
                  'user': {'CodLoginApp': 7, 'CodUsuario': 2, 'Nome': 'user', 'Ativo': 'S'},
                },
              ),
            );
          },
        ),
      );
      expect(await repository.validateCurrentPassword(nome: 'user', currentPassword: '1234'), isTrue);
      expect(QueueOperator.available(8), isTrue);
      await expectLater(repository.login('user', '1234'), throwsA(isA<UserApiException>()));
      expect(QueueOperator.available(7), isFalse);
    });

    for (final status in [400, 401, 403, 404, 409, 500, 503]) {
      test('QR com HTTP $status não repete login nem chama cadastro', () async {
        final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
        addTearDown(dio.close);
        final requests = <RequestOptions>[];
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: status),
                ),
              );
            },
          ),
        );
        final qr = SystemQRCodeData.fromJson({
          'NomeUsuario': 'Ana',
          'SenhaUsuario': 'AbCd',
          'CodUsuario': 2,
          'CodEmpresa': 3,
        });
        await expectLater(
          UserRepositoryImpl(dio: dio).loginViaQRCode(qr, isCurrent: () => true),
          throwsA(isA<UserApiException>()),
        );
        final call = requests.single;
        expect(call.uri.path, '/expedicao/login-app/qr');
        expect(call.headers['X-Fila'], '1');
        expect(call.followRedirects, false);
        expect(call.data, {'Nome': 'Ana', 'Senha': 'AbCd', 'CodUsuario': 2, 'CodEmpresa': 3});
      });
    }

    test('preserva a capitalização até o servidor em login, criação e alterações', () async {
      final sentPasswords = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sentPasswords.add((options.data as Map)['Senha'] as String);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: options.path.endsWith('create-login-app') ? 201 : 200,
                data: {
                  'message': 'ok',
                  'user': {'CodLoginApp': 1, 'Nome': 'user', 'Ativo': 'S'},
                },
              ),
            );
          },
        ),
      );
      final repo = UserRepositoryImpl(dio: dio);
      await repo.login('user', 'AnTiGa123');
      await repo.createUser(nome: 'user', senha: 'AnTiGa123');
      final user = (await repo.login('user', 'AnTiGa123')).user;
      await repo.putAppUser(user.copyWith(senha: 'NoVa123'));
      await repo.changePassword(nome: 'user', currentPassword: 'AnTiGa123', newPassword: 'NoVa123');
      expect(sentPasswords, ['AnTiGa123', 'AnTiGa123', 'AnTiGa123', 'NoVa123', 'AnTiGa123', 'NoVa123']);
    });

    test('should reject passwords over 20 characters before issuing requests', () async {
      var requests = 0;
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests++;
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );
      final repo = UserRepositoryImpl(dio: dio);
      final failure = throwsA(isA<UserApiException>().having((e) => e.message, 'message', contains('20 caracteres')));
      await expectLater(repo.login('user', 'a' * 21), failure);
      await expectLater(repo.createUser(nome: 'user', senha: 'a' * 21), failure);
      await expectLater(repo.changePassword(nome: 'user', currentPassword: 'old1', newPassword: 'a' * 21), failure);
      await expectLater(
        repo.putAppUser(AppUser.fromJson({'CodLoginApp': 1, 'Nome': 'user', 'Ativo': 'S', 'Senha': 'a' * 21})),
        failure,
      );
      expect(requests, 0);
    });

    test('should preserve a registration validation error without dumping its payload', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 400,
                  data: {
                    'message': 'Nome indisponivel',
                    'code': 'INVALID_PAYLOAD',
                    'errors': [
                      {'message': 'Escolha outro nome', 'received': 'sensitive-value'},
                    ],
                  },
                ),
              ),
            );
          },
        ),
      );
      await expectLater(
        UserRepositoryImpl(dio: dio).createUser(nome: 'user', senha: 'AbCd'),
        throwsA(
          isA<UserApiException>()
              .having((e) => e.message, 'message', 'Nome indisponivel')
              .having((e) => e.validationMessages, 'details', ['Escolha outro nome'])
              .having((e) => e.code, 'code', 'INVALID_PAYLOAD')
              .having((e) => e.statusCode, 'status', 400)
              .having((e) => e.originalException, 'cause', isA<DioException>()),
        ),
      );
    });

    test('should use a safe fallback for malformed registration error bodies', () async {
      for (final body in [
        null,
        '<html>private error</html>',
        {'message': 123},
      ]) {
        final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
        addTearDown(dio.close);
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response(requestOptions: options, statusCode: 400, data: body),
                ),
              );
            },
          ),
        );
        await expectLater(
          UserRepositoryImpl(dio: dio).createUser(nome: 'user', senha: 'AbCd'),
          throwsA(
            isA<UserApiException>().having(
              (e) => e.message,
              'message',
              'Erro de validação no cadastro. Verifique os dados informados.',
            ),
          ),
        );
      }
    });

    test('login mapeia DioException de conexao para UserApiException', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(requestOptions: options, type: DioExceptionType.connectionError, message: 'simulated'),
            );
          },
        ),
      );

      final repo = UserRepositoryImpl(dio: dio);

      await expectLater(
        repo.login('user', 'secret'),
        throwsA(isA<UserApiException>().having((UserApiException e) => e.message, 'message', contains('conexão'))),
      );
    });

    test('should send the exact company and operator only for the first link', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      final calls = <RequestOptions>[];
      final data = {'CodLoginApp': 9, 'Nome': 'Operador', 'Ativo': 'S', 'CodUsuario': 7};
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            calls.add(options);
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {'message': 'ok', 'user': data}));
          },
        ),
      );
      final repo = UserRepositoryImpl(dio: dio);
      final user = AppUser.fromJson(data);
      await expectLater(repo.putAppUser(user, linkOperator: true), throwsA(isA<UserApiException>()));
      final profile = UserSystemModel.fromJson({'CodEmpresa': 2, 'CodUsuario': 7, 'Ativo': 'S'});
      await repo.putAppUser(user.copyWith(userSystemModel: profile), linkOperator: true);
      expect(calls.single.method, 'PUT');
      expect(calls.single.queryParameters, {'CodLoginApp': 9});
      expect(calls.single.data, {'CodEmpresa': 2, 'CodUsuario': 7});
    });

    test('should ignore grants from a global login and reject ambiguous lists', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      addTearDown(dio.close);
      final user = {
        'CodLoginApp': 9,
        'Nome': 'Operador',
        'Ativo': 'S',
        'CodUsuario': 7,
        'CodSetorEstoque': 7,
        'EditaCarrinhoOutroUsuario': 'S',
      };
      Object data = user;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {'data': data}));
          },
        ),
      );
      final repo = UserRepositoryImpl(dio: dio);
      final result = await repo.getAppUser(9);
      expect(result.codSetorEstoque, isNull);
      expect(result.editaCarrinhoOutroUsuario.code, 'N');
      data = [user, user];
      await expectLater(repo.getAppUser(9), throwsA(isA<UserApiException>()));
    });

    test('getAppUser consulta GET /expedicao/login-app', () async {
      String? requestedPath;
      final dio = Dio(BaseOptions(baseUrl: 'http://stub.test'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestedPath = options.path;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{
                  'message': 'Usuário encontrado',
                  'data': <String, dynamic>{'CodLoginApp': 9, 'Ativo': 'S', 'Nome': 'Joao'},
                  'total': 1,
                },
              ),
            );
          },
        ),
      );

      final repo = UserRepositoryImpl(dio: dio);
      final user = await repo.getAppUser(9);

      expect(requestedPath, contains('/expedicao/login-app'));
      expect(requestedPath, isNot(contains('consult-login-app')));
      expect(user.codLoginApp, 9);
      expect(user.nome, 'Joao');
    });
  });
}
