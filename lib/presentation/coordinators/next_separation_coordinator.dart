import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/resolve_separation_user_link/resolve_separation_user_link_params.dart';
import 'package:data7_expedicao/domain/usecases/resolve_separation_user_link/resolve_separation_user_link_usecase.dart';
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

class NextSeparationAssignmentError extends NextSeparationResult {
  final int codSepararEstoque;

  const NextSeparationAssignmentError(this.codSepararEstoque);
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
  final ResolveSeparationUserLinkUseCase _resolveLink;
  final IUserSessionService _userSessionService;
  final NextSeparationUserUseCase _nextSeparationUserUseCase;
  final GetSeparationConsultationUseCase _getSeparationConsultationUseCase;

  const NextSeparationCoordinator({
    required ResolveSeparationUserLinkUseCase resolveLink,
    required IUserSessionService userSessionService,
    required NextSeparationUserUseCase nextSeparationUserUseCase,
    required GetSeparationConsultationUseCase getSeparationConsultationUseCase,
  }) : _resolveLink = resolveLink,
       _userSessionService = userSessionService,
       _nextSeparationUserUseCase = nextSeparationUserUseCase,
       _getSeparationConsultationUseCase = getSeparationConsultationUseCase;

  Future<NextSeparationResult> findNextSeparation({
    Future<bool> Function()? waitUntilReady,
    bool Function()? canPresent,
  }) async {
    final appUser = await _userSessionService.loadUserSession();

    if (appUser == null || appUser.ativo != Situation.ativo || appUser.userSystemModel?.ativo != Situation.ativo) {
      return const NextSeparationSessionError();
    }

    final userSystemModel = appUser.userSystemModel!;
    final params = NextSeparationUserParams(
      codEmpresa: userSystemModel.codEmpresa ?? 0,
      codUsuario: userSystemModel.codUsuario,
      codSetorEstoque: userSystemModel.codSetorEstoque,
      userSystemModel: userSystemModel,
    );

    if (!params.hasValidSector) {
      return const NextSeparationInvalidSector();
    }

    Future<bool> sameOperator() async {
      final session = await _userSessionService.loadUserSession();
      final current = session?.userSystemModel;
      return !(session?.codLoginApp != appUser.codLoginApp ||
          session?.ativo != Situation.ativo ||
          current == null ||
          current.codEmpresa != params.codEmpresa ||
          current.codUsuario != params.codUsuario ||
          current.codSetorEstoque != params.codSetorEstoque ||
          current.ativo != userSystemModel.ativo);
    }

    final result = await _nextSeparationUserUseCase(params);

    // A atribuição ocorre uma única vez. Após avisos, repetir apenas as leituras.
    do {
      if (waitUntilReady != null && !await waitUntilReady()) return const NextSeparationSessionError();
      if (!await sameOperator()) return const NextSeparationSessionError();
      final outcome = await _readResult(params, result);
      if (!await sameOperator()) return const NextSeparationSessionError();
      if (canPresent == null || canPresent()) return outcome;
    } while (waitUntilReady != null);
    return const NextSeparationSessionError();
  }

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
      final link = await _resolveLink(
        ResolveSeparationUserLinkParams(
          separation: separateConsultation,
          codUsuario: params.codUsuario,
          codSetorEstoque: params.codSetorEstoque!,
        ),
      );
      if (link.isError()) return const NextSeparationConsultError('Não foi possível confirmar o vínculo do setor.');
      if (link.getOrNull() != true) return NextSeparationAssignmentError(document);
      return NextSeparationReady(separateConsultation);
    }

    final failure = result.exceptionOrNull();
    final errorMessage = AppFailure.forUser(failure, fallback: 'Erro ao buscar a próxima separação');
    return NextSeparationSearchError(errorMessage);
  }
}
