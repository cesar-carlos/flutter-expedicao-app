import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_params.dart';
import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_usecase.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/get_separation_consultation/get_separation_consultation_params.dart';
import 'package:data7_expedicao/domain/usecases/get_separation_consultation/get_separation_consultation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_params.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_success.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_usecase.dart';

sealed class NextSeparationResult {
  const NextSeparationResult();
}

class NextSeparationSessionError extends NextSeparationResult {
  const NextSeparationSessionError();
}

class NextSeparationInvalidSector extends NextSeparationResult {
  const NextSeparationInvalidSector();
}

class NextSeparationEmpty extends NextSeparationResult {
  final String message;

  const NextSeparationEmpty(this.message);
}

class NextSeparationSearchError extends NextSeparationResult {
  final String message;

  const NextSeparationSearchError(this.message);
}

class NextSeparationCompleted extends NextSeparationResult {
  const NextSeparationCompleted();
}

class NextSeparationConsultError extends NextSeparationResult {
  final String message;

  const NextSeparationConsultError(this.message);
}

class NextSeparationNotFound extends NextSeparationResult {
  final int codSepararEstoque;

  const NextSeparationNotFound(this.codSepararEstoque);
}

class NextSeparationReady extends NextSeparationResult {
  final SeparateConsultationModel separation;

  const NextSeparationReady(this.separation);
}

class NextSeparationCoordinator {
  final CheckSeparationUserSectorCompletionUseCase _checkCompletion;
  final IUserSessionService _userSessionService;
  final NextSeparationUserUseCase _nextSeparationUserUseCase;
  final GetSeparationConsultationUseCase _getSeparationConsultationUseCase;

  const NextSeparationCoordinator({
    required CheckSeparationUserSectorCompletionUseCase checkCompletion,
    required IUserSessionService userSessionService,
    required NextSeparationUserUseCase nextSeparationUserUseCase,
    required GetSeparationConsultationUseCase getSeparationConsultationUseCase,
  }) : _checkCompletion = checkCompletion,
       _userSessionService = userSessionService,
       _nextSeparationUserUseCase = nextSeparationUserUseCase,
       _getSeparationConsultationUseCase = getSeparationConsultationUseCase;

  int get sessionGeneration => _nextSeparationUserUseCase.sessionGeneration;

  Future<NextSeparationResult> findNextSeparation({
    Future<bool> Function()? waitUntilReady,
    bool Function()? canPresent,
    bool Function()? accessCurrent,
    String? Function()? connectionId,
  }) async {
    final generation = sessionGeneration;
    if (!await _userSessionService.hasActiveSession()) return const NextSeparationSessionError();
    final appUser = await _userSessionService.loadUserSession();

    if (generation != sessionGeneration ||
        appUser == null ||
        appUser.codUsuario != appUser.userSystemModel?.codUsuario ||
        appUser.ativo != Situation.ativo ||
        appUser.userSystemModel?.ativo != Situation.ativo) {
      return const NextSeparationSessionError();
    }

    final userSystemModel = appUser.userSystemModel!;
    final params = NextSeparationUserParams(
      codLoginApp: appUser.codLoginApp,
      codEmpresa: userSystemModel.codEmpresa ?? 0,
      codUsuario: userSystemModel.codUsuario,
      codSetorEstoque: userSystemModel.codSetorEstoque,
      userSystemModel: userSystemModel,
    );

    if (!params.hasValidSector) {
      return const NextSeparationInvalidSector();
    }

    Future<bool> sameOperator() async {
      if (!await _userSessionService.hasActiveSession()) return false;
      final session = await _userSessionService.loadUserSession();
      final current = session?.userSystemModel;
      return await _userSessionService.hasActiveSession() &&
          (accessCurrent?.call() ?? true) &&
          generation == sessionGeneration &&
          session?.codLoginApp == appUser.codLoginApp &&
          session?.ativo == Situation.ativo &&
          current != null &&
          session?.codUsuario == params.codUsuario &&
          current.codEmpresa == params.codEmpresa &&
          current.codUsuario == params.codUsuario &&
          current.codSetorEstoque == params.codSetorEstoque &&
          current.ativo == userSystemModel.ativo;
    }

    final result = await _nextSeparationUserUseCase(params, validateAccess: sameOperator);

    // A atribuição ocorre uma única vez. Após avisos, repetir apenas as leituras.
    var connectionChanges = 0;
    while (true) {
      if (waitUntilReady != null && !await waitUntilReady()) return const NextSeparationSessionError();
      if (!await sameOperator() || generation != sessionGeneration) return const NextSeparationSessionError();
      final connection = connectionId?.call();
      final needsRead = result.getOrNull()?.codSepararEstoque != null;
      if (needsRead && connectionId != null && connection == null) return _connectionChanged;
      var outcome = await _readResult(params, result);
      if (outcome is NextSeparationReady && (connectionId == null || connectionId() == connection)) {
        try {
          await _nextSeparationUserUseCase.revalidate(params, outcome.separation.codSepararEstoque, sameOperator);
        } catch (error) {
          outcome = NextSeparationConsultError(AppFailure.forUser(error, fallback: 'Falha ao revalidar a pendencia.'));
        }
      }
      if (!await sameOperator() || generation != sessionGeneration) return const NextSeparationSessionError();
      if (needsRead && connectionId != null && connectionId() != connection) {
        if (++connectionChanges > 1) return _connectionChanged;
        continue;
      }
      if (canPresent == null || canPresent()) return outcome;
      if (waitUntilReady == null) return const NextSeparationSessionError();
    }
  }

  static const _connectionChanged = NextSeparationConsultError(
    'A conexão mudou durante a consulta. Aguarde a reconexão.',
  );

  Future<NextSeparationResult> _readResult(
    NextSeparationUserParams params,
    Result<NextSeparationUserSuccess> result,
  ) async {
    final success = result.getOrNull();
    if (success != null) {
      final document = success.codSepararEstoque;
      if (document == null) return const NextSeparationEmpty('Não há separações disponíveis para o seu setor.');

      final consultResult = await _getSeparationConsultationUseCase.call(
        GetSeparationConsultationParams(codEmpresa: params.codEmpresa, codSepararEstoque: document),
      );

      if (consultResult.isError()) {
        final failure = consultResult.exceptionOrNull();
        final message = AppFailure.forUser(failure, fallback: 'Erro ao consultar separação');
        return NextSeparationConsultError(message);
      }

      final separateConsultation = consultResult.getOrNull();
      if (separateConsultation == null) {
        return NextSeparationNotFound(document);
      }

      if (separateConsultation.codEmpresa != params.codEmpresa ||
          separateConsultation.codSepararEstoque != document ||
          (separateConsultation.situacao != ExpeditionSituation.aguardando &&
              separateConsultation.situacao != ExpeditionSituation.separando)) {
        return const NextSeparationConsultError('Documento divergente ou indisponível para separação.');
      }
      final link = await _checkCompletion(
        CheckSeparationUserSectorCompletionParams(
          codEmpresa: params.codEmpresa,
          codSepararEstoque: document,
          codUsuario: params.codUsuario,
          codSetorEstoque: params.codSetorEstoque!,
        ),
      );
      if (link.isError()) return const NextSeparationConsultError('Confira o vínculo e a conclusão do setor.');
      if (link.getOrNull() == true) return const NextSeparationCompleted();
      return NextSeparationReady(separateConsultation);
    }

    final failure = result.exceptionOrNull();
    final errorMessage = AppFailure.forUser(failure, fallback: 'Erro ao buscar a próxima separação');
    return NextSeparationSearchError(errorMessage);
  }
}
