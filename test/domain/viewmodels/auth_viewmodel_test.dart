import 'dart:io';
import 'dart:async';
import 'package:data7_expedicao/data/repositories/user_system_repository_impl.dart';
import 'package:data7_expedicao/data/services/user_system_api_service.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/user_system/user_system_list_page.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/user/login_user_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';

void main() {
  test(
    'reconnect refreshes the exact company without cache, ignores old replies and disables revoked tickets',
    () async {
      final api = _Api();
      final repo = UserSystemRepositoryImpl(apiService: api);
      final user = _userSystemModel(codUsuario: 1, nomeUsuario: 'Ana');
      final service = _FakeUserSessionService(
        session: AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana', codUsuario: 1, userSystemModel: user),
      );
      var valid = true;
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSystemRepository: repo,
        userSessionService: service,
        hasCredential: (_) => valid,
        invalidateCredential: () async {
          valid = false;
        },
      );
      addTearDown(vm.dispose);
      final initial = vm.checkAuthStatus();
      await Future<void>.delayed(Duration.zero);
      api.responses.single.complete(user);
      await initial;
      expect(vm.queueReady, isTrue);
      await vm.queueConnectionChanged(false);
      expect(vm.queueReady, isFalse);
      final old = vm.queueConnectionChanged(true);
      await vm.queueConnectionChanged(false);
      final fresh = vm.queueConnectionChanged(true);
      expect(vm.queueReady, isFalse);
      expect(api.queries, [(1, false), (1, true), (1, true)]);
      api.responses.last.complete(UserSystemModel.fromJson({...user.toMap(), 'CodSetorEstoque': 0}));
      await fresh;
      api.responses[1].complete(user);
      await old;
      expect(vm.currentUser!.userSystemModel!.codSetorEstoque, 0);
      expect(service.session!.userSystemModel!.codSetorEstoque, 0);
      final resumed = vm.queueConnectionChanged(true);
      api.responses.last.complete(user);
      await resumed;
      expect(vm.currentUser!.userSystemModel!.codSetorEstoque, 10);
      expect(vm.queueReady, isTrue);
      final revoked = vm.queueConnectionChanged(true);
      api.responses.last.completeError(UserApiException('revoked', statusCode: 401));
      await revoked;
      expect(valid, isFalse);
      expect(vm.queueReady, isFalse);
      valid = true;
      final lateReply = vm.queueConnectionChanged(true);
      await vm.logout();
      api.responses.last.complete(user);
      await lateReply;
      expect(vm.currentUser, isNull);
      expect(service.session, isNull);
      expect(vm.queueReady, isFalse);
    },
  );

  test('operator cache ignores stale replies after a server change', () async {
    final api = _Api();
    final repository = UserSystemRepositoryImpl(apiService: api);
    final pending = repository.getUserById(1);
    SessionGeneration.advance();
    final current = repository.getUserById(1);
    api.responses.last.complete(_userSystemModel(codUsuario: 1, nomeUsuario: 'Servidor B'));
    expect((await current)?.nomeUsuario, 'Servidor B');
    api.responses.first.complete(_userSystemModel(codUsuario: 1, nomeUsuario: 'Servidor A'));
    await expectLater(pending, throwsA(isA<UserApiException>()));
    expect((await repository.getUserById(1))?.nomeUsuario, 'Servidor B');
    expect(api.responses, hasLength(2));
  });

  test('failed user confirmation cancels the pending credential exactly once', () async {
    var cancelled = 0;
    var activated = 0;
    final repo = _FakeUserRepository()
      ..response = LoginResponse(
        message: 'OK',
        user: AppUser(codLoginApp: 1, ativo: Situation.ativo, nome: 'Ana', codUsuario: 1),
        cancel: () async {
          cancelled++;
        },
        activate: () async {
          activated++;
        },
      );
    final viewModel = AuthViewModel(
      loginUserUseCase: LoginUserUseCase(repo),
      userSessionService: _FakeUserSessionService(),
      userSystemRepository: _FakeUserSystemRepository(),
    );
    await viewModel.login('Ana', '1234');
    expect(viewModel.status, AuthStatus.error);
    expect(activated, 0);
    expect(cancelled, 1);
  });

  for (final linked in [true, false]) {
    test('login manual com vínculo $linked não persiste após falha de ativação', () async {
      final service = _FakeUserSessionService();
      final repo = _FakeUserRepository()
        ..response = LoginResponse(
          message: 'ok',
          user: AppUser(codLoginApp: 10, nome: 'Maria', ativo: Situation.ativo, codUsuario: linked ? 1 : null),
          activate: () async {
            throw StateError('falha');
          },
        );
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(repo),
        userSessionService: service,
        userSystemRepository: _FakeUserSystemRepository(user: _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria')),
      );
      await vm.login('Maria', 'Abcd');
      expect(vm.status, AuthStatus.error);
      expect(service.savedSessions, isEmpty);
      expect(vm.currentUser, isNull);
    });
  }

  group('AuthViewModel.checkAuthStatus', () {
    test('recusa restauração com outro login vinculado ao mesmo operador', () async {
      final user = _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria');
      final service = _FakeUserSessionService(
        session: AppUser(codLoginApp: 77, ativo: Situation.ativo, nome: 'Maria', codUsuario: 1, userSystemModel: user),
      );
      final auth = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: service,
        userSystemRepository: _FakeUserSystemRepository(user: user),
      );
      await auth.checkAuthStatus();
      expect(auth.status, AuthStatus.unauthenticated);
      expect(service.session, isNull);
    });

    for (final mode in ['missing', 'denied', 'write', 'invalid']) {
      test('complete session rejected after $mode', () async {
        final user = _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria');
        final service = _FakeUserSessionService(
          session: AppUser(
            codLoginApp: 10,
            ativo: Situation.ativo,
            nome: 'Maria',
            codUsuario: 1,
            userSystemModel: user,
          ),
        )..failWrite = mode == 'write';
        final vm = AuthViewModel(
          loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
          userSessionService: service,
          userSystemRepository: _FakeUserSystemRepository(
            user: mode == 'missing' ? null : user,
            error: switch (mode) {
              'invalid' => UserApiException('invalid', code: 'INVALID_RESPONSE'),
              'denied' => UserApiException('denied', statusCode: 403),
              _ => null,
            },
          ),
        );
        await vm.checkAuthStatus();
        expect(vm.status, AuthStatus.unauthenticated);
        expect(service.session, isNull);
        expect(vm.currentUser, isNull);
      });
    }

    test('a failed refresh after operator selection cannot leave an authenticated session', () async {
      final initial = AppUser(codLoginApp: 10, ativo: Situation.ativo, nome: 'Maria');
      final service = _FakeUserSessionService(session: initial);
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: service,
        userSystemRepository: _FakeUserSystemRepository(),
      );
      await vm.checkAuthStatus();
      await expectLater(vm.updateUserAfterSelection(initial.copyWith(codUsuario: 1)), throwsStateError);
      expect(vm.status, AuthStatus.unauthenticated);
      expect(service.session, isNull);
    });

    test('mantem autenticado quando sessao completa falha no refresh', () async {
      final existingSystemUser = _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria');
      final sessionService = _FakeUserSessionService(
        session: AppUser(
          codLoginApp: 10,
          ativo: Situation.ativo,
          nome: 'Maria',
          codUsuario: 1,
          userSystemModel: existingSystemUser,
        ),
      );
      final repository = _FakeUserSystemRepository(error: UserApiException('offline', statusCode: 503));
      final viewModel = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessionService,
        userSystemRepository: repository,
      );

      await viewModel.checkAuthStatus();

      expect(viewModel.status, equals(AuthStatus.authenticated));
      expect(viewModel.currentUser?.userSystemModel, equals(existingSystemUser));
      expect(sessionService.clearCount, equals(0));
      expect(sessionService.savedSessions, isEmpty);
    });

    test('nao autentica quando sessao incompleta falha no carregamento autoritativo', () async {
      final sessionService = _FakeUserSessionService(
        session: AppUser(codLoginApp: 10, ativo: Situation.ativo, nome: 'Maria', codUsuario: 1),
      );
      final repository = _FakeUserSystemRepository(error: UserApiException('offline', statusCode: 503));
      final viewModel = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessionService,
        userSystemRepository: repository,
      );

      await viewModel.checkAuthStatus();

      expect(viewModel.status, equals(AuthStatus.unauthenticated));
      expect(viewModel.currentUser, isNull);
      expect(viewModel.username, isEmpty);
      expect(sessionService.clearCount, equals(1));
      expect(sessionService.savedSessions, isEmpty);
    });

    test('autentica e regrava sessao quando sessao incompleta carrega dados autoritativos', () async {
      final authoritativeUser = _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria');
      final sessionService = _FakeUserSessionService(
        session: AppUser(codLoginApp: 10, ativo: Situation.ativo, nome: 'Maria', codUsuario: 1),
      );
      final repository = _FakeUserSystemRepository(user: authoritativeUser);
      final viewModel = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessionService,
        userSystemRepository: repository,
      );

      await viewModel.checkAuthStatus();

      expect(viewModel.status, equals(AuthStatus.authenticated));
      expect(viewModel.currentUser?.userSystemModel, equals(authoritativeUser));
      expect(sessionService.clearCount, equals(0));
      expect(sessionService.savedSessions, hasLength(1));
      expect(sessionService.savedSessions.single.userSystemModel, equals(authoritativeUser));
    });

    test('mantem needsUserSelection quando a sessao salva ainda nao tem codUsuario', () async {
      final sessionService = _FakeUserSessionService(
        session: AppUser(codLoginApp: 10, ativo: Situation.ativo, nome: 'Maria'),
      );
      final repository = _FakeUserSystemRepository(user: _userSystemModel(codUsuario: 1, nomeUsuario: 'Maria'));
      final viewModel = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessionService,
        userSystemRepository: repository,
      );

      await viewModel.checkAuthStatus();

      expect(viewModel.status, equals(AuthStatus.needsUserSelection));
      expect(viewModel.currentUser?.codUsuario, isNull);
      expect(sessionService.savedSessions, isEmpty);
      expect(sessionService.clearCount, equals(0));
    });
  });
}

class _FakeUserSessionService implements IUserSessionService {
  _FakeUserSessionService({this.session});

  AppUser? session;
  final List<AppUser> savedSessions = <AppUser>[];
  int clearCount = 0;
  bool failWrite = false;

  @override
  Future<void> clearUserSession() async {
    clearCount++;
    session = null;
  }

  @override
  Future<bool> hasActiveSession() async => session != null;

  @override
  Future<bool> isUserLoggedIn() async => session != null;

  @override
  Future<AppUser?> loadUserSession() async => session;

  @override
  Future<void> saveUserSession(AppUser appUser) async {
    if (failWrite) throw StateError('storage');
    savedSessions.add(appUser);
    session = appUser;
  }

  @override
  Future<void> updateUserSession(AppUser appUser) async {
    session = appUser;
  }
}

class _FakeUserSystemRepository implements UserSystemRepository {
  _FakeUserSystemRepository({this.user, this.error});

  final UserSystemModel? user;
  final Object? error;

  @override
  Future<UserSystemModel?> getUserById(int codUsuario, {int? codEmpresa, bool refreshQueue = false}) async {
    if (error != null) {
      throw error!;
    }
    return user;
  }

  @override
  Future<UserSystemListPage> getUsers({int? codEmpresa, Situation? apenasAtivos, Pagination? pagination}) {
    throw UnimplementedError();
  }

  @override
  Future<Map<String, dynamic>> getUserSystemInfo(int codUsuario) {
    throw UnimplementedError();
  }

  @override
  Future<UserSystemListPage> searchUsersByName(
    String nome, {
    int? codEmpresa,
    Situation apenasAtivos = Situation.ativo,
    Pagination? pagination,
  }) {
    throw UnimplementedError();
  }
}

class _Api extends Fake implements UserSystemApiService {
  final responses = <Completer<UserSystemModel?>>[];
  final queries = <(int?, bool)>[];
  @override
  Future<UserSystemModel?> getUserById(int codUsuario, {int? codEmpresa, bool refreshQueue = false}) {
    queries.add((codEmpresa, refreshQueue));
    responses.add(Completer<UserSystemModel?>());
    return responses.last.future;
  }
}

class _FakeUserRepository implements UserRepository {
  LoginResponse? response;
  @override
  Future<bool> changePassword({required String nome, required String currentPassword, required String newPassword}) {
    throw UnimplementedError();
  }

  @override
  Future<CreateUserResponse> createUser({
    required String nome,
    required String senha,
    File? profileImage,
    int? codUsuario,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<AppUserConsultation> getAppUser(int codLoginApp) {
    throw UnimplementedError();
  }

  @override
  Future<LoginResponse> login(String nome, String senha) async {
    return response!;
  }

  @override
  Future<AppUserConsultation> putAppUser(AppUser appUser, {bool linkOperator = false}) {
    throw UnimplementedError();
  }

  @override
  Future<bool> validateCurrentPassword({required String nome, required String currentPassword}) {
    throw UnimplementedError();
  }
}

UserSystemModel _userSystemModel({required int codUsuario, required String nomeUsuario}) {
  return UserSystemModel(
    codUsuario: codUsuario,
    codLoginApp: nomeUsuario == 'Ana' ? 9 : 10,
    nomeUsuario: nomeUsuario,
    ativo: Situation.ativo,
    codEmpresa: 1,
    nomeEmpresa: 'Empresa Teste',
    codContaFinanceira: 'CONTA001',
    nomeContaFinanceira: 'Conta Teste',
    nomeCaixaOperador: 'Caixa Teste',
    codSetorEstoque: 10,
    nomeSetorEstoque: 'Setor Principal',
    permiteSepararForaSequencia: Situation.ativo,
    visualizaTodasSeparacoes: Situation.ativo,
    expedicaoObrigaEscanearPrateleira: Situation.inativo,
    permiteConferirForaSequencia: Situation.inativo,
    visualizaTodasConferencias: Situation.inativo,
    permiteArmazenarForaSequencia: Situation.inativo,
    visualizaTodasArmazenagem: Situation.inativo,
    editaCarrinhoOutroUsuario: Situation.inativo,
    salvaCarrinhoOutroUsuario: Situation.inativo,
    excluiCarrinhoOutroUsuario: Situation.inativo,
    expedicaoEntregaBalcaoPreVenda: Situation.inativo,
  );
}
