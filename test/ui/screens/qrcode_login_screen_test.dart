import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:result_dart/result_dart.dart';

import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/core/constants/scan_failure_codes.dart';
import 'package:data7_expedicao/domain/models/user_system/user_system_list_page.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/domain/usecases/user/login_user_usecase.dart';
import 'package:data7_expedicao/domain/usecases/user/register_via_qrcode_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';
import 'package:data7_expedicao/l10n/app_localizations.dart';
import 'package:data7_expedicao/ui/screens/qrcode_login_screen.dart';
import 'package:data7_expedicao/ui/services/camera_barcode_scan_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QRCodeLoginScreen', () {
    late _FakeCameraBarcodeScanService scanService;
    late _FakeRegisterViaQRCodeUseCase registerUseCase;
    late _FakeUserSessionService sessionService;
    late _FakeUserSystemRepository userSystemRepository;
    late AuthViewModel authViewModel;
    var credential = true;

    setUp(() {
      scanService = _FakeCameraBarcodeScanService();
      registerUseCase = _FakeRegisterViaQRCodeUseCase();
      sessionService = _FakeUserSessionService();
      userSystemRepository = _FakeUserSystemRepository();
      credential = true;
      authViewModel = AuthViewModel(
        hasCredential: (_) => credential,
        loginUserUseCase: LoginUserUseCase(_FakeUserRepository()),
        userSessionService: sessionService,
        userSystemRepository: userSystemRepository,
      );
    });

    testWidgets('should show loading indicator while scan is in progress', (tester) async {
      final completer = Completer<Result<String>>();
      scanService.nextResultBuilder = () => completer.future;

      await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));

      await tester.tap(find.text('Escanear QR Code'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(scanService.callCount, equals(1));

      completer.complete(
        Failure(DataFailure(message: 'Scan cancelado pelo usuario', code: ScanFailureCodes.cancelled)),
      );
      await tester.pump();
    });

    testWidgets('should show confirmation failure with retry actions and rescan on retry', (tester) async {
      scanService.nextResult = Success(_validQrJson);
      registerUseCase.nextResult = Failure(RegisterViaQRCodeFailure.userConfirmationFailed());

      await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));

      await tester.tap(find.text('Escanear QR Code'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Nao foi possivel confirmar o usuario no sistema apos o login. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.text('Voltar ao login'), findsOneWidget);
      expect(scanService.callCount, equals(1));

      scanService.nextResult = Success(_validQrJson);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();

      expect(scanService.callCount, equals(2));
    });

    testWidgets('should map permission denied scan failure by code', (tester) async {
      scanService.nextResult = Failure(
        DataFailure(message: 'raw permission message', code: ScanFailureCodes.permissionDenied),
      );

      await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));

      await tester.tap(find.text('Escanear QR Code'));
      await tester.pump();

      expect(find.text('Permissão de câmera negada. Libere o acesso à câmera e tente novamente.'), findsOneWidget);
      expect(find.textContaining('raw permission message'), findsNothing);
    });

    testWidgets('QR inválido não inicia login e nova leitura Base64 usa o perfil confirmado pelo servidor', (
      tester,
    ) async {
      final repository = _FakeUserRepository();
      final useCase = RegisterViaQRCodeUseCase(
        userRepository: repository,
        userSystemRepository: userSystemRepository,
        userSessionService: sessionService,
      );
      final confirmed = _userSystemModel(codUsuario: 123, nomeUsuario: 'Maria');
      userSystemRepository.user = confirmed;
      scanService.nextResult = Success('%%%');
      await tester.pumpWidget(_buildScreen(authViewModel, scanService, useCase));

      await tester.tap(find.text('Escanear QR Code'));
      await tester.pump();

      expect(repository.logins, isEmpty);
      expect(sessionService.session, isNull);
      expect(find.text('Tentar novamente'), findsOneWidget);

      final json = jsonEncode({
        'CodUsuario': 123,
        'CodEmpresa': 1,
        'NomeUsuario': 'Maria',
        'SenhaUsuario': 'Ação1234',
        'EditaCarrinhoOutroUsuario': 'S',
      });
      scanService.nextResult = Success(base64Encode(utf8.encode(json)));
      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(repository.logins, [('Maria', 'Ação1234')]);
      expect(authViewModel.status, AuthStatus.authenticated);
      expect(sessionService.session?.userSystemModel, same(confirmed));
      expect(authViewModel.currentUser?.userSystemModel?.editaCarrinhoOutroUsuario, Situation.inativo);
    });

    testWidgets('dois toques no mesmo quadro iniciam uma única leitura', (tester) async {
      final pending = Completer<Result<String>>();
      scanService.nextResultBuilder = () => pending.future;
      await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));
      await tester.tap(find.text('Escanear QR Code'));
      await tester.tap(find.text('Escanear QR Code'));
      expect(scanService.callCount, 1);
      pending.complete(Failure(DataFailure(message: 'cancelado')));
      await tester.pump();
    });

    for (final leave in [true, false]) {
      testWidgets('descarta retorno tardio após ${leave ? 'sair da tela' : 'trocar operador'}', (tester) async {
        final repo = _FakeUserRepository()..pause = Completer<void>();
        userSystemRepository.user = _userSystemModel(codUsuario: 123, nomeUsuario: 'Maria');
        scanService.nextResult = Success(_validQrJson);
        final useCase = RegisterViaQRCodeUseCase(
          userRepository: repo,
          userSessionService: sessionService,
          userSystemRepository: userSystemRepository,
        );
        await tester.pumpWidget(_buildScreen(authViewModel, scanService, useCase));
        await tester.tap(find.text('Escanear QR Code'));
        await tester.pump();
        if (leave) {
          await tester.pumpWidget(const SizedBox());
        } else {
          SessionGeneration.advance();
          sessionService.session = AppUser(codLoginApp: 222, ativo: Situation.ativo, nome: 'Outro');
        }
        repo.pause!.complete();
        await tester.pump();
        expect(sessionService.session?.codLoginApp, leave ? null : 222);
        expect(authViewModel.isAuthenticated, false);
      });
    }

    testWidgets('sem confirmação da sessão não anuncia sucesso', (tester) async {
      scanService.nextResult = Success(_validQrJson);
      registerUseCase.nextResult = Success(
        RegisterViaQRCodeSuccess(
          user: AppUser(codLoginApp: 99, ativo: Situation.ativo, nome: 'Maria'),
        ),
      );
      await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));
      await tester.tap(find.text('Escanear QR Code'));
      await tester.pump();
      expect(authViewModel.isAuthenticated, false);
      expect(find.textContaining('Login realizado com sucesso'), findsNothing);
      expect(find.text('Tentar novamente'), findsOneWidget);
    });

    for (final signed in [false, true]) {
      testWidgets('QR só ativa o perfil confirmado com credencial válida (prova $signed)', (tester) async {
        credential = signed;
        final authoritativeUser = _userSystemModel(codUsuario: 123, nomeUsuario: 'Maria');
        final confirmedUser = AppUser(
          codLoginApp: 99,
          ativo: Situation.ativo,
          nome: 'Maria',
          codUsuario: 123,
          userSystemModel: authoritativeUser,
        );

        userSystemRepository.user = authoritativeUser;
        scanService.nextResult = Success(_validQrJson);
        registerUseCase.nextResultBuilder = () async {
          await sessionService.saveUserSession(confirmedUser);
          return Success(RegisterViaQRCodeSuccess(user: confirmedUser, message: 'Cadastro realizado com sucesso'));
        };

        await tester.pumpWidget(_buildScreen(authViewModel, scanService, registerUseCase));

        await tester.tap(find.text('Escanear QR Code'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        if (!signed) {
          expect(authViewModel.status, AuthStatus.unauthenticated);
          expect(authViewModel.currentUser, isNull);
          expect(find.text('Cadastro realizado com sucesso'), findsNothing);
          return;
        }
        expect(authViewModel.status, equals(AuthStatus.authenticated));
        expect(authViewModel.currentUser?.userSystemModel, equals(authoritativeUser));
        expect(find.text('Cadastro realizado com sucesso'), findsOneWidget);
      });
    }
  });
}

Widget _buildScreen(
  AuthViewModel authViewModel,
  CameraBarcodeScanService scanService,
  RegisterViaQRCodeUseCase registerUseCase,
) {
  return MaterialApp(
    locale: const Locale('pt', 'BR'),
    localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: AppLocalizations.supportedLocales,
    home: ChangeNotifierProvider<AuthViewModel>.value(
      value: authViewModel,
      child: QRCodeLoginScreen(scanService: scanService, registerViaQRCodeUseCase: registerUseCase),
    ),
  );
}

const String _validQrJson =
    '{"CodUsuario":123,"NomeUsuario":"Maria","SenhaUsuario":"1234","CodEmpresa":1,"NomeEmpresa":"Empresa Teste"}';

class _FakeCameraBarcodeScanService extends CameraBarcodeScanService {
  Result<String>? nextResult;
  Future<Result<String>> Function()? nextResultBuilder;
  int callCount = 0;

  @override
  Future<Result<String>> scan(BuildContext context) async {
    callCount++;
    final builder = nextResultBuilder;
    if (builder != null) {
      return builder();
    }
    return nextResult ?? Failure(DataFailure(message: 'Scan cancelado pelo usuario', code: ScanFailureCodes.cancelled));
  }
}

class _FakeRegisterViaQRCodeUseCase extends RegisterViaQRCodeUseCase {
  _FakeRegisterViaQRCodeUseCase()
    : super(
        userRepository: _FakeUserRepository(),
        userSystemRepository: _FakeUserSystemRepository(),
        userSessionService: _FakeUserSessionService(),
      );

  Result<RegisterViaQRCodeSuccess>? nextResult;
  Future<Result<RegisterViaQRCodeSuccess>> Function()? nextResultBuilder;

  @override
  Future<Result<RegisterViaQRCodeSuccess>> call(RegisterViaQRCodeParams params) async {
    final builder = nextResultBuilder;
    if (builder != null) {
      return builder();
    }
    return nextResult ?? Failure(const RegisterViaQRCodeFailure(message: 'Falha nao configurada'));
  }
}

class _FakeUserSessionService implements IUserSessionService {
  AppUser? session;

  @override
  Future<void> clearUserSession() async {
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
    session = appUser;
  }

  @override
  Future<void> updateUserSession(AppUser appUser) async {
    session = appUser;
  }
}

class _FakeUserSystemRepository implements UserSystemRepository {
  UserSystemModel? user;

  @override
  Future<UserSystemModel?> getUserById(int codUsuario, {int? codEmpresa, bool refreshQueue = false}) async => user;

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

class _FakeUserRepository implements UserRepository, IQRCodeLoginRepository {
  Completer<void>? pause;
  @override
  Future<LoginResponse> loginViaQRCode(SystemQRCodeData qr, {required bool Function() isCurrent}) async {
    await pause?.future;
    return login(qr.nomeUsuario, qr.senhaUsuario);
  }

  final logins = <(String, String)>[];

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
    logins.add((nome, senha));
    return LoginResponse(
      message: 'OK',
      user: AppUser(codLoginApp: 99, ativo: Situation.ativo, nome: nome, codUsuario: 123),
    );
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
    codLoginApp: 99,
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
