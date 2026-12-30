import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'dart:io';
import 'dart:async';
import 'package:data7_expedicao/data/repositories/user_system_repository_impl.dart';
import 'package:data7_expedicao/data/services/user_system_api_service.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';

import 'package:flutter/foundation.dart' show ValueNotifier;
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
  final profile = _userSystemModel(codUsuario: 1, nomeUsuario: 'Ana');
  final account = AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana', codUsuario: 1);

  for (final changesAgain in [false, true]) {
    test('should revalidate the QR handoff after reconnect, connection changed again=$changesAgain', () async {
      final api = _Api();
      final user = account.copyWith(userSystemModel: profile);
      final sessions = _FakeUserSessionService(session: user);
      final changes = ValueNotifier<int>(0);
      final access = OperatorAccess();
      var credential = true;
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessions,
        userSystemRepository: UserSystemRepositoryImpl(apiService: api),
        queueChanges: changes,
        access: access,
        hasCredential: (_) => credential,
      );
      addTearDown(vm.dispose);
      final connection = vm.connectionRevision;
      final generation = SessionGeneration.current;
      await vm.queueConnectionChanged(false);
      await vm.queueConnectionChanged(true);
      final login = vm.confirmQRCodeLogin(user, generation, () => true, connection: connection);
      await Future<void>.delayed(Duration.zero);
      expect(api.queries, [(1, true)]);
      expect(access.permits(1), isFalse);
      if (changesAgain) await vm.queueConnectionChanged(false);
      api.responses.single.complete(UserSystemModel.fromJson({...profile.toMap(), 'CodSetorEstoque': 0}));
      expect(await login, !changesAgain);
      expect(access.permits(1), !changesAgain);
      if (!changesAgain) {
        expect(vm.currentUser?.userSystemModel?.codSetorEstoque, 0);
        credential = false;
        changes.value++;
        await Future<void>.delayed(Duration.zero);
      }
      expect(vm.currentUser, isNull);
      expect(vm.isAuthenticated, isFalse);
      expect(access.permits(1), isFalse);
      expect(sessions.session, isNull);
      expect(sessions.clearCount, 1);
    });
  }

  test('should persist only the signed profile when manual login discovers one company', () async {
    final api = _Api();
    final sessions = _FakeUserSessionService();
    final login = _FakeUserRepository()..response = LoginResponse(user: account, message: 'ok');
    final vm = AuthViewModel(
      loginUserUseCase: LoginUserUseCase(login),
      userSessionService: sessions,
      userSystemRepository: UserSystemRepositoryImpl(apiService: api),
      hasCredential: (_) => true,
    );
    addTearDown(vm.dispose);
    final pending = vm.login('Ana', 'Teste');
    await Future<void>.delayed(Duration.zero);
    api.responses.single.complete(profile);
    await Future<void>.delayed(Duration.zero);
    expect(api.queries, [(null, false), (1, true)]);
    expect(sessions.savedSessions, isEmpty);
    api.responses.last.complete(
      UserSystemModel.fromJson({...profile.toMap(), 'CodSetorEstoque': null, 'VisualizaTodasSeparacoes': 'N'}),
    );
    await pending;
    expect(vm.isAuthenticated, isTrue);
    final saved = sessions.savedSessions.single.userSystemModel!;
    expect(saved.visualizaTodasSeparacoes, Situation.inativo);
    expect(saved.codSetorEstoque, isNull);
  });

  for (final reason in ['ambiguous', 'missing ticket', 'different company']) {
    test('should deny operational access and suggest QR when manual profile is $reason', () async {
      final sessions = _FakeUserSessionService();
      final api = _Api();
      final login = _FakeUserRepository()..response = LoginResponse(user: account, message: 'ok');
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(login),
        userSessionService: sessions,
        userSystemRepository: UserSystemRepositoryImpl(apiService: api),
        hasCredential: (_) => reason == 'different company',
      );
      addTearDown(vm.dispose);
      final pending = vm.login('Ana', 'Teste');
      await Future<void>.delayed(Duration.zero);
      if (reason == 'ambiguous') {
        api.responses.single.completeError(UserApiException('ambiguous', statusCode: 409));
      } else {
        api.responses.single.complete(profile);
        if (reason == 'different company') {
          await Future<void>.delayed(Duration.zero);
          api.responses.last.complete(UserSystemModel.fromJson({...profile.toMap(), 'CodEmpresa': 2}));
        }
      }
      await pending;
      expect(vm.status, AuthStatus.error);
      if (reason != 'different company') expect(vm.errorMessage, contains('QR Code'));
      expect(sessions.savedSessions, isEmpty);
      expect(vm.queueReady, isFalse);
    });
  }

  for (final linked in [true, false]) {
    test('sem prova não restaura edição nem libera após vínculo (vinculado $linked)', () async {
      final api = _Api();
      final sessions = _FakeUserSessionService(
        session: linked
            ? account.copyWith(userSystemModel: profile)
            : AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana'),
      );
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessions,
        userSystemRepository: UserSystemRepositoryImpl(apiService: api),
        hasCredential: (_) => false,
      );
      addTearDown(vm.dispose);
      await vm.checkAuthStatus();
      if (!linked) {
        expect(vm.status, AuthStatus.needsUserSelection);
        await vm.updateUserAfterSelection(account.copyWith(userSystemModel: profile));
      }
      expect(vm.status, AuthStatus.unauthenticated);
      expect(sessions.session, isNull);
      expect(api.queries, isEmpty);
    });
  }

  test('should recheck exact company with a ticket and block actions until confirmed', () async {
    final access = OperatorAccess();
    final active = ActiveSeparations()..access = access;
    final sessions = _FakeUserSessionService(session: account.copyWith(userSystemModel: profile));
    final api = _Api();
    final vm = AuthViewModel(
      loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
      userSessionService: sessions,
      userSystemRepository: UserSystemRepositoryImpl(apiService: api),
      access: access,
      hasCredential: (_) => true,
    );
    addTearDown(vm.dispose);
    final initial = vm.checkAuthStatus();
    await Future<void>.delayed(Duration.zero);
    expect(active.beginEdit(1, 32)(), isFalse);
    api.responses.single.complete(profile);
    await initial;
    final allowed = active.beginEdit(1, 32);
    expect(allowed(), isTrue);
    expect(active.beginEdit(2, 32)(), isFalse);
    await vm.queueConnectionChanged(false);
    final reconnect = vm.queueConnectionChanged(true);
    expect(allowed(), isFalse);
    expect(api.queries, [(1, true), (1, true)]);
    expect(
      active.prepareMutation('separacao.item.bipar', {'CodEmpresa': 1, 'CodSepararEstoque': 32}),
      throwsStateError,
    );
    expect(
      active.prepareMutation('separacao.item.bipar.resolver', {'CodEmpresa': 1, 'CodUsuario': 1}),
      throwsStateError,
    );
    api.responses.last.complete(UserSystemModel.fromJson({...profile.toMap(), 'CodSetorEstoque': 0}));
    await reconnect;
    expect(active.beginEdit(1, 32)(), isTrue);
    expect(allowed(), isFalse);
    expect(vm.currentUser?.userSystemModel?.codSetorEstoque, 0);
    expect(vm.queueReady, isFalse);
    final failed = vm.queueConnectionChanged(true);
    api.responses.last.completeError(UserApiException('offline', statusCode: 503));
    await failed;
    expect(vm.currentUser, isNull);
    expect(access.permits(1), isFalse);
    expect(sessions.session, isNull);
  });

  test('should discard a late profile after logout during refresh', () async {
    final api = _Api();
    final sessions = _FakeUserSessionService(session: account.copyWith(userSystemModel: profile));
    final vm = AuthViewModel(
      loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
      userSessionService: sessions,
      userSystemRepository: UserSystemRepositoryImpl(apiService: api),
      hasCredential: (_) => true,
    );
    addTearDown(vm.dispose);
    final initial = vm.checkAuthStatus();
    await Future<void>.delayed(Duration.zero);
    api.responses.single.complete(profile);
    await initial;
    final lateReply = vm.queueConnectionChanged(true);
    await vm.logout();
    api.responses.last.complete(profile);
    await lateReply;
    expect(vm.currentUser, isNull);
    expect(sessions.session, isNull);
  });

  test('should keep the same global account scoped to the selected company', () async {
    final api = _Api();
    final sessions = _FakeUserSessionService(
      session: AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana'),
    );
    final vm = AuthViewModel(
      loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
      userSessionService: sessions,
      userSystemRepository: UserSystemRepositoryImpl(apiService: api),
      hasCredential: (_) => true,
    );
    addTearDown(vm.dispose);
    await vm.checkAuthStatus();
    final selected = UserSystemModel.fromJson({...profile.toMap(), 'CodLoginApp': null, 'CodEmpresa': 2});
    final pending = vm.updateUserAfterSelection(account.copyWith(userSystemModel: selected));
    expect(sessions.savedSessions, isEmpty);
    expect(api.queries, [(2, true)]);
    api.responses.single.complete(
      UserSystemModel.fromJson({...profile.toMap(), 'CodEmpresa': 2, 'CodSetorEstoque': 7}),
    );
    await pending;
    expect(sessions.savedSessions.single.userSystemModel?.codSetorEstoque, 7);
    await expectLater(vm.updateUserAfterSelection(account.copyWith(userSystemModel: profile)), throwsStateError);
    expect(vm.currentUser?.userSystemModel?.codEmpresa, 2);
    expect(vm.queueReady, isTrue);
  });

  test(
    'reconnect refreshes the exact company without cache, ignores old replies and disables revoked tickets',
    () async {
      final api = _Api();
      final repo = UserSystemRepositoryImpl(apiService: api);
      final user = _userSystemModel(codUsuario: 1, nomeUsuario: 'Ana');
      final service = _FakeUserSessionService(
        session: AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana', codUsuario: 1, userSystemModel: user),
      );
      final vm = AuthViewModel(
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSystemRepository: repo,
        userSessionService: service,
        hasCredential: (_) => true,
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
      expect(api.queries, [(1, true), (1, true), (1, true)]);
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
      expect(service.clearCount, 1);
      expect(vm.queueReady, isFalse);
      final calls = api.queries.length;
      await vm.queueConnectionChanged(true);
      expect(api.queries, hasLength(calls));
      expect(vm.currentUser, isNull);
      expect(service.session, isNull);
      expect(vm.queueReady, isFalse);
    },
  );

  test('should discard old replies and avoid cached permissions after a server change', () async {
    final api = _Api();
    final repository = UserSystemRepositoryImpl(apiService: api);
    final pending = repository.getUserById(1);
    SessionGeneration.advance();
    final current = repository.getUserById(1);
    api.responses.last.complete(_userSystemModel(codUsuario: 1, nomeUsuario: 'Servidor B'));
    expect((await current)?.nomeUsuario, 'Servidor B');
    api.responses.first.complete(_userSystemModel(codUsuario: 1, nomeUsuario: 'Servidor A'));
    await expectLater(pending, throwsA(isA<UserApiException>()));
    final next = repository.getUserById(1);
    expect(api.responses, hasLength(3));
    api.responses.last.completeError(UserApiException('Empresa ambígua', statusCode: 409));
    await expectLater(next, throwsA(isA<UserApiException>()));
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

    test('não autoriza permissões em cache quando falha a confirmação do perfil', () async {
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

      expect(viewModel.status, AuthStatus.unauthenticated);
      expect(viewModel.currentUser, isNull);
      expect(sessionService.clearCount, 1);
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
        hasCredential: (_) => true,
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
