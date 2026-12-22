import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'dart:io';
import 'package:data7_expedicao/data/services/queue_revocations.dart';
import 'package:dio/dio.dart';

import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/core/network/dio_config.dart';
import 'package:data7_expedicao/data/dtos/create_user_dto.dart';
import 'package:data7_expedicao/data/dtos/create_user_response_dto.dart';
import 'package:data7_expedicao/data/dtos/login_dto.dart';
import 'package:data7_expedicao/data/dtos/login_response_dto.dart';
import 'package:data7_expedicao/data/dtos/api_error_dto.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';

class UserRepositoryImpl implements UserRepository, IQRCodeLoginRepository {
  UserRepositoryImpl({Dio? dio}) : _dioOverride = dio;

  final Dio? _dioOverride;

  Dio get _dio => _dioOverride ?? DioConfig.instance;

  String get _baseUrl {
    final override = _dioOverride;
    if (override != null) {
      final u = override.options.baseUrl;
      if (u.isEmpty) {
        return u;
      }
      return u.endsWith('/') ? u.substring(0, u.length - 1) : u;
    }
    return DioConfig.baseUrl;
  }

  @override
  Future<CreateUserResponse> createUser({
    required String nome,
    required String senha,
    File? profileImage,
    int? codUsuario,
  }) async {
    final createUserDto = CreateUserDto.fromDomainParams(
      nome: nome,
      senha: senha,
      profileImage: profileImage,
      codUsuario: codUsuario,
    );

    _validatePasswordLength(senha);
    if (!createUserDto.isValid) {
      throw UserApiException('Dados de usuário inválidos', statusCode: 400, isValidationError: true);
    }

    return await _createUserWithDto(createUserDto);
  }

  @override
  Future<LoginResponse> login(String nome, String senha) => _authenticate(nome, senha, session: true);

  @override
  Future<LoginResponse> loginViaQRCode(SystemQRCodeData qr, {required bool Function() isCurrent}) =>
      _authenticate(qr.nomeUsuario, qr.senhaUsuario, session: true, qr: qr, isCurrent: isCurrent);

  Future<LoginResponse> _authenticate(
    String nome,
    String senha, {
    required bool session,
    SystemQRCodeData? qr,
    bool Function()? isCurrent,
  }) async {
    final attempt = session ? QueueOperator.beginLogin() : null;
    try {
      if (attempt != null) {
        await QueueOperator.flushRevocations();
        if (!QueueOperator.current(attempt)) throw StateError('Login substituido.');
      }
      _validatePasswordLength(senha);
      final loginDto = LoginDto(nome: nome, senha: senha);

      final url = '$_baseUrl/expedicao/login-app';
      if (isCurrent?.call() == false) throw StateError('Leitura encerrada.');
      final client = _dio;
      final response = await client.post(
        qr == null ? url : '$url/qr',
        data: {
          ...loginDto.toApiRequest(),
          if (qr != null) ...{'CodUsuario': qr.codUsuario, 'CodEmpresa': qr.codEmpresa},
        },
        options: Options(headers: {if (session) 'X-Fila': '1'}, followRedirects: false),
      );

      if (response.statusCode == 200) {
        final ticket = response.headers.value('x-fila');
        final revocations = QueueRevocations(client, url);
        if (attempt != null) {
          await QueueOperator.prepare(
            attempt: attempt,
            ticket: ticket,
            persist: revocations.persist,
            revoke: revocations.send,
          );
        }
        // Bug AA: valida tipo de response.data antes de chamar fromJson.
        // Servidor pode retornar `null`, `String` ou estrutura inesperada
        // — o fromJson direto produz mensagem de erro confusa para o
        // usuario. Aqui detectamos cedo e mensagem clara.
        final data = response.data;
        if (data is! Map<String, dynamic>) {
          throw UserApiException(
            'Resposta de login em formato invalido (esperava JSON object, recebeu ${data.runtimeType})',
            statusCode: 200,
          );
        }
        final user = data['user'];
        bool positive(Object? id) => id is int && id > 0 && id <= 2147483647;
        if (user is! Map ||
            !positive(user['CodLoginApp']) ||
            user['Ativo'] != 'S' ||
            user['Nome'] is! String ||
            (user['Nome'] as String).trim().isEmpty ||
            (qr != null && user['CodUsuario'] != qr.codUsuario) ||
            (user['CodUsuario'] != null && !positive(user['CodUsuario'])) ||
            (qr != null && !QueueOperator.hasTicket)) {
          throw UserApiException('Resposta de autenticação inválida.', code: 'INVALID_RESPONSE');
        }
        final loginResponseDto = LoginResponseDto.fromJson(data);
        final result = loginResponseDto.toDomain();
        if (attempt == null) return result;
        if (!QueueOperator.current(attempt)) throw StateError('Login substituído.');
        return LoginResponse(
          message: result.message,
          user: result.user,
          isCurrent: () => QueueOperator.current(attempt) && url == '$_baseUrl/expedicao/login-app',
          cancel: () => QueueOperator.cancelLogin(attempt),
          activate: () async {
            await revocations.recover();
            if (!QueueOperator.current(attempt)) throw StateError('Login substituído.');
            QueueOperator.bind(result.user.codLoginApp, ticket, user: result.user.codUsuario, revoke: revocations.send);
            final active = QueueOperator.generation;
            await QueueOperator.flushRevocations();
            if (!QueueOperator.current(active)) throw StateError('Sessão encerrada.');
          },
        );
      } else {
        throw UserApiException('Erro inesperado no login', statusCode: response.statusCode);
      }
    } on DioException catch (e) {
      if (attempt != null && !QueueOperator.current(attempt)) {
        throw UserApiException('A sessão mudou durante o login.', statusCode: 409);
      }
      if (e.response?.statusCode == 401) {
        throw UserApiException('Credenciais inválidas', statusCode: 401);
      }

      final errorDto = ApiErrorDto.connectionError(_getErrorMessage(e));
      throw UserApiException(errorDto.message, statusCode: e.response?.statusCode, originalException: e);
    } on UserApiException {
      if (attempt != null) await QueueOperator.cancelLogin(attempt);
      // Bug FF: nao envolver UserApiException em outra UserApiException.
      rethrow;
    } catch (e) {
      if (attempt != null) await QueueOperator.cancelLogin(attempt);
      throw UserApiException('Erro interno: $e', statusCode: 500, originalException: e);
    }
  }

  Future<CreateUserResponse> _createUserWithDto(CreateUserDto dto) async {
    try {
      final url = '$_baseUrl/expedicao/create-login-app';

      final requestData = await dto.toApiRequest();
      final response = await _dio.post(url, data: requestData);

      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final responseDto = CreateUserResponseDto.fromApiResponse(response.data);
          final userResponse = CreateUserResponse.fromJson(responseDto.toDomain());

          return userResponse;
        } catch (e) {
          throw UserApiException('Erro ao processar resposta da API: $e', statusCode: response.statusCode);
        }
      } else {
        throw UserApiException('Erro inesperado: Status ${response.statusCode}', statusCode: response.statusCode);
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 400) {
        final body = e.response?.data;
        final rawMessage = body is Map ? body['message'] : null;
        final rawCode = body is Map ? body['code'] : null;
        final rawErrors = body is Map ? body['errors'] : null;
        final validationMessages = <String>[];
        if (rawErrors is List) {
          for (final error in rawErrors) {
            final message = error is Map ? error['message'] : error;
            if (message is String && message.trim().isNotEmpty) {
              validationMessages.add(message.trim());
            }
          }
        }
        throw UserApiException(
          rawMessage is String && rawMessage.trim().isNotEmpty
              ? rawMessage.trim()
              : 'Erro de validação no cadastro. Verifique os dados informados.',
          statusCode: 400,
          code: rawCode is String ? rawCode : null,
          isValidationError: true,
          validationMessages: List.unmodifiable(validationMessages),
          originalException: e,
        );
      }

      final errorDto = ApiErrorDto.connectionError(_getErrorMessage(e));
      throw UserApiException(errorDto.message, statusCode: e.response?.statusCode, originalException: e);
    } on UserApiException {
      // Bug FF: nao envolver UserApiException em outra UserApiException
      // (causava mensagem/stackTrace duplicados).
      rethrow;
    } catch (e) {
      final errorDto = ApiErrorDto.connectionError('Erro inesperado: $e');
      throw UserApiException(errorDto.message, originalException: e);
    }
  }

  @override
  Future<AppUserConsultation> getAppUser(int codLoginApp) async {
    try {
      final url = '$_baseUrl/expedicao/login-app';
      final response = await _dio.get(url, queryParameters: {'CodLoginApp': codLoginApp});

      if (response.statusCode == 200) {
        final responseData = response.data;

        if (responseData is Map<String, dynamic> && responseData.containsKey('data')) {
          final parsed = _parseAppUserData(responseData['data']);
          if (parsed != null && parsed.codLoginApp == codLoginApp) {
            return parsed;
          }
          throw UserApiException('Dados do usuário não encontrados na resposta', statusCode: 200);
        } else {
          throw UserApiException('Formato de resposta inválido', statusCode: 200);
        }
      } else {
        throw UserApiException('Erro inesperado: Status ${response.statusCode}', statusCode: response.statusCode);
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        final errorMessage = e.response?.data is Map<String, dynamic>
            ? (e.response!.data['message'] ?? 'Usuário não encontrado')
            : 'Usuário não encontrado';

        throw UserApiException(errorMessage, statusCode: 404);
      }

      final errorDto = ApiErrorDto.connectionError(_getErrorMessage(e));
      throw UserApiException(errorDto.message, statusCode: e.response?.statusCode, originalException: e);
    } catch (e) {
      if (e is UserApiException) {
        rethrow;
      }

      throw UserApiException('Erro interno ao consultar usuário: $e', statusCode: 500, originalException: e);
    }
  }

  @override
  Future<AppUserConsultation> putAppUser(AppUser appUser, {bool linkOperator = false}) async {
    try {
      final generation = QueueOperator.generation;
      final profile = appUser.userSystemModel;
      if (linkOperator &&
          ((profile?.codEmpresa ?? 0) <= 0 ||
              (appUser.codUsuario ?? 0) <= 0 ||
              profile?.codUsuario != appUser.codUsuario ||
              profile?.codLoginApp != null ||
              profile?.ativo.code != 'S' ||
              !appUser.isActive ||
              appUser.codLoginApp <= 0)) {
        throw UserApiException('Selecione um operador disponível na empresa.', isValidationError: true);
      }
      if (appUser.senha != null) _validatePasswordLength(appUser.senha!);
      final url = '$_baseUrl/expedicao/login-app';
      final response = await _dio.put(
        url,
        queryParameters: {'CodLoginApp': appUser.codLoginApp},
        data: {
          if (linkOperator) ...{'CodUsuario': appUser.codUsuario, 'CodEmpresa': profile?.codEmpresa},
          if (!linkOperator) 'FotoUsuario': appUser.fotoUsuario,
          if (!linkOperator && appUser.senha != null) 'Senha': appUser.senha,
        },
      );
      if (response.statusCode == 200) {
        if (QueueOperator.current(generation) &&
            QueueOperator.available(appUser.codLoginApp) &&
            (appUser.senha != null ||
                !appUser.isActive ||
                (appUser.codUsuario != null && appUser.codUsuario != QueueOperator.user))) {
          await QueueOperator.logout();
        }
        final responseData = response.data;

        if (responseData is Map<String, dynamic> &&
            responseData.containsKey('user') &&
            responseData.containsKey('message')) {
          final userData = responseData['user'];
          if (userData is Map<String, dynamic> &&
              userData['CodLoginApp'] is int &&
              userData['CodLoginApp'] == appUser.codLoginApp &&
              (userData['CodUsuario'] == null || userData['CodUsuario'] is int) &&
              userData['CodUsuario'] == appUser.codUsuario) {
            return AppUserConsultation.fromJson(userData);
          } else {
            throw UserApiException('Dados do usuário não encontrados na resposta', statusCode: 200);
          }
        } else {
          throw UserApiException('Formato de resposta inválido', statusCode: 200);
        }
      } else {
        throw UserApiException('Erro inesperado: Status ${response.statusCode}', statusCode: response.statusCode);
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 400) {
        final errorData = e.response?.data;
        String errorMessage = 'Erro ao atualizar usuário';

        if (errorData is Map<String, dynamic>) {
          errorMessage = errorData['message'] ?? errorData['error'] ?? 'Dados inválidos enviados para o servidor';
        } else if (errorData is String) {
          errorMessage = errorData;
        }

        throw UserApiException(errorMessage, statusCode: 400);
      }

      final errorDto = ApiErrorDto.connectionError(_getErrorMessage(e));
      throw UserApiException(errorDto.message, statusCode: e.response?.statusCode, originalException: e);
    } catch (e) {
      if (e is UserApiException) {
        rethrow;
      }

      throw UserApiException('Erro interno ao atualizar usuário: $e', statusCode: 500, originalException: e);
    }
  }

  @override
  Future<bool> validateCurrentPassword({required String nome, required String currentPassword}) async {
    try {
      // Usar o endpoint de login para validar a senha atual
      await _authenticate(nome, currentPassword, session: false);
      return true; // Se não deu erro, a senha está correta
    } on UserApiException catch (e) {
      if (e.statusCode == 401) {
        return false; // Senha incorreta
      }
      // Re-lança outros erros (conexão, servidor, etc.)
      rethrow;
    } catch (e) {
      // Re-lança erros inesperados
      rethrow;
    }
  }

  @override
  Future<bool> changePassword({
    required String nome,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final generation = QueueOperator.generation;
      _validatePasswordLength(newPassword);
      // Bug CC corrigido: antes fazia login DUAS VEZES — uma em
      // `validateCurrentPassword` e outra para obter o CodLoginApp
      // (2x carga no servidor + lentidao percebida pelo usuario).
      // Agora um unico login serve para validar E obter o user.
      final LoginResponse loginResponse;
      try {
        loginResponse = await _authenticate(nome, currentPassword, session: false);
      } on UserApiException catch (e) {
        if (e.statusCode == 401) {
          throw UserApiException('Senha atual incorreta', statusCode: 401, isValidationError: true);
        }
        rethrow;
      }
      final user = loginResponse.user;
      if (!QueueOperator.current(generation)) throw StateError('Sessao alterada.');

      final url = '$_baseUrl/expedicao/login-app';
      final response = await _dio.put(
        url,
        queryParameters: {'CodLoginApp': user.codLoginApp},
        data: {'Senha': newPassword},
      );

      if (response.statusCode == 200) {
        if (QueueOperator.current(generation) && QueueOperator.available(user.codLoginApp)) {
          await QueueOperator.logout();
        }
        return true;
      } else {
        throw UserApiException('Erro ao alterar senha: Status ${response.statusCode}', statusCode: response.statusCode);
      }
    } on UserApiException {
      rethrow;
    } catch (e) {
      throw UserApiException('Erro ao alterar senha: $e', statusCode: 500, originalException: e);
    }
  }

  AppUserConsultation? _parseAppUserData(Object? userData) {
    if (userData is Map && userData['CodLoginApp'] is int) {
      // Uma consulta global de conta não determina o perfil da empresa.
      return AppUserConsultation.fromJson({
        for (final key in const ['CodLoginApp', 'CodUsuario', 'Nome', 'Ativo']) key: userData[key],
      });
    }
    if (userData is List && userData.length == 1) {
      return _parseAppUserData(userData.single);
    }
    return null;
  }

  void _validatePasswordLength(String password) {
    if (password.length > 20) {
      throw UserApiException('Senha deve ter no máximo 20 caracteres', statusCode: 400, isValidationError: true);
    }
  }

  String _getErrorMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return 'Tempo limite de conexão excedido';
      case DioExceptionType.sendTimeout:
        return 'Tempo limite de envio excedido';
      case DioExceptionType.receiveTimeout:
        return 'Tempo limite de resposta excedido';
      case DioExceptionType.connectionError:
        return 'Erro de conexão - Verifique URL e porta';
      case DioExceptionType.cancel:
        return 'Operação cancelada';
      default:
        return 'Erro de comunicação: ${e.message}';
    }
  }
}
