import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/data/services/user_session_service.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/usecases/user/register_via_qrcode_usecase.dart';

import 'register_via_qrcode_usecase_test.mocks.dart';

@GenerateMocks([UserRepository, UserSystemRepository, UserSessionService])
void main() {
  group('RegisterViaQRCodeUseCase', () {
    late RegisterViaQRCodeUseCase useCase;
    late _Login repository;
    late MockUserSystemRepository profiles;
    late MockUserSessionService sessions;
    late RegisterViaQRCodeParams params;
    late UserSystemModel operator;

    setUp(() {
      repository = _Login();
      profiles = MockUserSystemRepository();
      sessions = MockUserSessionService();
      useCase = RegisterViaQRCodeUseCase(
        userRepository: repository,
        userSystemRepository: profiles,
        userSessionService: sessions,
      );
      const json = '{"CodUsuario":123,"NomeUsuario":"Teste QR","SenhaUsuario":"AbCd","CodEmpresa":1}';
      final qr = SystemQRCodeData.fromQRCodeString(base64Encode(utf8.encode(json))).getOrNull()!;
      params = RegisterViaQRCodeParams(qrCodeData: qr);
      operator = UserSystemModel.fromJson({
        'CodUsuario': 123,
        'CodEmpresa': 1,
        'CodLoginApp': 456,
        'NomeUsuario': 'Teste QR',
        'Ativo': 'S',
      });
      when(profiles.getUserById(123, codEmpresa: 1, refreshQueue: true)).thenAnswer((_) async => operator);
      when(sessions.saveUserSession(any)).thenAnswer((_) async {});
      when(sessions.clearUserSession()).thenAnswer((_) async {});
    });

    test('primeiro acesso sem CodLoginApp usa uma única operação e confirma o perfil antes de salvar', () async {
      final result = await useCase(params);
      expect(result.isSuccess(), true);
      expect(result.getOrNull()?.user.userSystemModel, same(operator));
      expect(repository.calls, 1);
      expect(repository.active, true);
      verifyInOrder([profiles.getUserById(123, codEmpresa: 1, refreshQueue: true), sessions.saveUserSession(any)]);
      verifyNever(sessions.clearUserSession());
    });

    for (final sector in [null, 0, 7]) {
      test('login e releitura aceitam CodSetorEstoque $sector', () async {
        final body = jsonEncode({
          'CodEmpresa': 1,
          'CodUsuario': 123,
          'NomeUsuario': 'Teste QR',
          'SenhaUsuario': 'AbCd',
          'CodSetorEstoque': sector,
        });
        final qr = SystemQRCodeData.fromQRCodeString(base64Encode(utf8.encode(body))).getOrNull()!;
        expect(qr.codSetorEstoque, sector);
        operator = UserSystemModel.fromJson({...operator.toMap(), 'CodSetorEstoque': sector});
        final result = await useCase(RegisterViaQRCodeParams(qrCodeData: qr));
        expect(result.isSuccess(), true);
        expect(result.getOrNull()?.user.userSystemModel?.codSetorEstoque, sector);
      });
    }

    for (final code in [400, 401, 403, 404, 409, 500, 503]) {
      test('recusa HTTP $code sem novo cadastro ou sessão', () async {
        repository.error = UserApiException('privado', statusCode: code);
        final result = await useCase(params);
        expect(result.isError(), true);
        expect(result.exceptionOrNull().toString(), isNot(contains('privado')));
        expect(repository.calls, 1);
        verifyZeroInteractions(profiles);
        verifyZeroInteractions(sessions);
      });
    }

    test('QR inválido não inicia operação', () async {
      final invalid = RegisterViaQRCodeParams(qrCodeData: SystemQRCodeData.fromJson({}));
      expect((await useCase(invalid)).isError(), true);
      expect(repository.calls, 0);
    });

    for (final account in [
      AppUser(codLoginApp: 456, ativo: Situation.inativo, nome: 'Teste QR', codUsuario: 123),
      AppUser(codLoginApp: 456, ativo: Situation.ativo, nome: 'Teste QR', codUsuario: 999),
      AppUser(codLoginApp: 0, ativo: Situation.ativo, nome: 'Teste QR', codUsuario: 123),
    ]) {
      test('recusa login divergente ${account.codLoginApp} ${account.codUsuario}', () async {
        repository.account = account;
        expect((await useCase(params)).isError(), true);
        expect(repository.discarded, 1);
        verifyZeroInteractions(profiles);
        verifyZeroInteractions(sessions);
      });
    }

    for (final field in ['CodEmpresa', 'CodUsuario', 'CodLoginApp', 'Ativo', 'ausente', 'erro']) {
      test('não persiste perfil com divergência em $field', () async {
        when(profiles.getUserById(123, codEmpresa: 1, refreshQueue: true)).thenAnswer((_) async {
          if (field == 'erro') throw UserApiException('falha', statusCode: 503);
          if (field == 'ausente') return null;
          return UserSystemModel.fromJson({...operator.toMap(), field: field == 'Ativo' ? 'N' : 999});
        });
        expect((await useCase(params)).isError(), true);
        verifyNever(sessions.saveUserSession(any));
        verify(sessions.clearUserSession()).called(1);
      });
    }

    test('falha de ativação cancela credencial antes de persistir', () async {
      repository.failActivation = true;
      expect((await useCase(params)).isError(), true);
      verifyNever(sessions.saveUserSession(any));
      expect(repository.discarded, 1);
    });

    test('troca de operador na reconsulta não grava nem limpa a sessão nova', () async {
      when(profiles.getUserById(123, codEmpresa: 1, refreshQueue: true)).thenAnswer((_) async {
        SessionGeneration.advance();
        return operator;
      });
      expect((await useCase(params)).isError(), true);
      verifyZeroInteractions(sessions);
    });

    test('sair durante a gravação invalida a sessão incompleta', () async {
      var visible = true;
      when(sessions.saveUserSession(any)).thenAnswer((_) async {
        visible = false;
      });
      final result = await useCase(RegisterViaQRCodeParams(qrCodeData: params.qrCodeData, isCurrent: () => visible));
      expect(result.isError(), true);
      verify(sessions.clearUserSession()).called(1);
    });
  });
}

class _Login implements IQRCodeLoginRepository {
  int calls = 0;
  int discarded = 0;
  bool active = false;
  bool failActivation = false;
  UserApiException? error;
  AppUser account = AppUser(codLoginApp: 456, ativo: Situation.ativo, nome: 'Teste QR', codUsuario: 123);

  @override
  Future<LoginResponse> loginViaQRCode(SystemQRCodeData qr, {required bool Function() isCurrent}) async {
    calls++;
    if (error case final failure?) throw failure;
    return LoginResponse(
      message: 'OK',
      user: account,
      activate: () async {
        if (failActivation) throw StateError('falha de ativação');
        active = true;
      },
      cancel: () async {
        discarded++;
      },
    );
  }
}
