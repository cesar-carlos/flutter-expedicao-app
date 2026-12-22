import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/models/user/login_response.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/domain/models/user/user_api_exception.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/base_usecase.dart';

class RegisterViaQRCodeParams {
  final SystemQRCodeData qrCodeData;

  final bool Function()? isCurrent;

  const RegisterViaQRCodeParams({required this.qrCodeData, this.isCurrent});

  bool get isValid => _validateFields().isEmpty;

  List<String> get validationErrors => _validateFields();

  List<String> _validateFields() {
    final errors = <String>[];

    if (qrCodeData.ativo != 'S') errors.add('Operador inativo');
    if (qrCodeData.nomeUsuario.trim().isEmpty || qrCodeData.nomeUsuario.trim().length > 30) {
      errors.add('Nome de usuário inválido');
    }
    if (qrCodeData.senhaUsuario.trim().isEmpty ||
        qrCodeData.senhaUsuario.length < 4 ||
        qrCodeData.senhaUsuario.length > 20) {
      errors.add('Senha inválida');
    }
    if (qrCodeData.codUsuario <= 0) {
      errors.add('Codigo do usuario deve ser maior que zero');
    }
    if (qrCodeData.codEmpresa <= 0) {
      errors.add('Codigo da empresa deve ser maior que zero');
    }

    return errors;
  }
}

class RegisterViaQRCodeSuccess {
  final AppUser user;
  final String message;

  final int generation;

  RegisterViaQRCodeSuccess({required this.user, this.message = 'Login realizado com sucesso.'})
    : generation = SessionGeneration.current;
}

class RegisterViaQRCodeFailure extends AppFailure {
  const RegisterViaQRCodeFailure({required super.message, super.code, super.exception});

  @override
  String get userMessage => message;

  factory RegisterViaQRCodeFailure.invalidQRCode(String details) {
    return RegisterViaQRCodeFailure(message: 'QR Code invalido: $details', code: 'INVALID_QRCODE');
  }

  factory RegisterViaQRCodeFailure.userConfirmationFailed([Object? exception]) {
    return RegisterViaQRCodeFailure(
      message: 'Nao foi possivel confirmar o usuario no sistema apos o login. Tente novamente.',
      code: 'USER_CONFIRMATION_FAILED',
      exception: exception is Exception ? exception : Exception(exception?.toString() ?? 'Falha ao confirmar usuario'),
    );
  }
}

class RegisterViaQRCodeUseCase extends UseCase<RegisterViaQRCodeSuccess, RegisterViaQRCodeParams> {
  RegisterViaQRCodeUseCase({
    required IQRCodeLoginRepository userRepository,
    required UserSystemRepository userSystemRepository,
    required IUserSessionService userSessionService,
  }) : _userRepository = userRepository,
       _userSystemRepository = userSystemRepository,
       _userSessionService = userSessionService;

  final IQRCodeLoginRepository _userRepository;
  final UserSystemRepository _userSystemRepository;
  final IUserSessionService _userSessionService;

  @override
  Future<Result<RegisterViaQRCodeSuccess>> call(RegisterViaQRCodeParams params) async {
    if (!params.isValid) {
      final errors = params.validationErrors.join(', ');
      return failure(RegisterViaQRCodeFailure.invalidQRCode(errors));
    }

    final qr = params.qrCodeData;
    bool visible() => params.isCurrent?.call() ?? true;
    if (!visible()) return failure(RegisterViaQRCodeFailure.userConfirmationFailed());

    LoginResponse? candidate;
    int? generation;
    var activating = false;
    var completed = false;
    try {
      // O repositório inicia a geração de login antes do primeiro await.
      final pending = _userRepository.loginViaQRCode(qr, isCurrent: visible);
      generation = SessionGeneration.current;
      void check() {
        SessionGeneration.check(generation!);
        if (!visible()) throw RegisterViaQRCodeFailure.userConfirmationFailed();
      }

      final response = candidate = await pending;
      check();
      final account = response.user;
      if (!response.isCurrent || !account.isActive || account.codLoginApp <= 0 || account.codUsuario != qr.codUsuario) {
        return failure(RegisterViaQRCodeFailure.userConfirmationFailed());
      }
      activating = true;
      await response.activateSession();
      check();
      final profile = await _userSystemRepository.getUserById(
        qr.codUsuario,
        codEmpresa: qr.codEmpresa,
        refreshQueue: true,
      );
      check();
      if (profile == null ||
          profile.codUsuario != qr.codUsuario ||
          profile.codEmpresa != qr.codEmpresa ||
          profile.codLoginApp != account.codLoginApp ||
          profile.ativo != Situation.ativo) {
        return failure(RegisterViaQRCodeFailure.userConfirmationFailed());
      }

      final user = account.copyWith(userSystemModel: profile);
      await _userSessionService.saveUserSession(user);
      check();
      completed = true;
      return success(RegisterViaQRCodeSuccess(user: user));
    } on UserApiException catch (error) {
      if (activating) return failure(RegisterViaQRCodeFailure.userConfirmationFailed());
      final message = switch (error.statusCode) {
        401 || 403 => 'Credenciais inválidas ou usuário inativo. Confira o cadastro no ERP.',
        404 => 'Atualize o servidor para usar o login por QR Code.',
        409 => 'Vínculo de operador divergente. Confira o cadastro no ERP.',
        400 => 'Dados de autenticação inválidos. Confira o QR Code.',
        503 => 'Validação do operador indisponível. Consulte o administrador.',
        _ => 'Falha ao confirmar o login. Verifique a conexão e tente novamente.',
      };
      return failure(RegisterViaQRCodeFailure(message: message, code: 'QR_LOGIN_FAILED'));
    } catch (_) {
      return failure(RegisterViaQRCodeFailure.userConfirmationFailed());
    } finally {
      if (!completed) {
        try {
          if (activating && generation == SessionGeneration.current) {
            await _userSessionService.clearUserSession();
          }
        } finally {
          await candidate?.cancelIfPending();
        }
      }
    }
  }
}
