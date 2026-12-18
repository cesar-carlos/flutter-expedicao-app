import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/repositories/i_start_separation_repository.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_failure.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_query.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';

class StartSeparationUseCase {
  final EditPermission? beginEdit;
  final BasicRepository<SeparateModel> _separateRepository;
  final BasicRepository<ExpeditionCartRouteModel> _cartRouteRepository;
  final IUserSessionService _userSessionService;

  final IStartSeparationRepository command;
  StartSeparationUseCase({
    this.beginEdit,
    required this.command,
    required BasicRepository<SeparateModel> separateRepository,
    required BasicRepository<ExpeditionCartRouteModel> cartRouteRepository,
    required IUserSessionService userSessionService,
  }) : _separateRepository = separateRepository,
       _cartRouteRepository = cartRouteRepository,
       _userSessionService = userSessionService;

  Future<Result<StartSeparationSuccess>> call(StartSeparationParams params) async {
    try {
      if (!params.isValid) {
        final errors = params.validationErrors;
        return failure(StartSeparationFailure.invalidParams('Parâmetros inválidos: ${errors.join(', ')}'));
      }

      final allowed = beginEdit?.call(params.codEmpresa, params.codOrigem);
      final session = await _userSessionService.loadUserSession();
      final user = session?.userSystemModel;
      if (session == null ||
          user == null ||
          user.codEmpresa != params.codEmpresa ||
          user.codUsuario <= 0 ||
          session.ativo != Situation.ativo ||
          user.ativo != Situation.ativo ||
          (user.codSetorEstoque ?? 0) < 0 ||
          params.origem != ExpeditionOrigem.separacaoEstoque) {
        throw Exception('Sessão inválida para iniciar separação.');
      }
      Future<bool> current() async {
        final now = await _userSessionService.loadUserSession();
        final operator = now?.userSystemModel;
        return allowed?.call() != false &&
            now?.codLoginApp == session.codLoginApp &&
            now?.ativo == Situation.ativo &&
            operator?.codEmpresa == params.codEmpresa &&
            operator?.ativo == Situation.ativo &&
            operator?.codUsuario == user.codUsuario &&
            operator?.codSetorEstoque == user.codSetorEstoque;
      }

      final separation = await _findSeparation(params);
      if (separation == null) {
        return failure(
          StartSeparationFailure.separationNotFound(params.codEmpresa, params.origem.code, params.codOrigem),
        );
      }

      final existing = await _findExistingCartRoute(params);
      if (separation.situacao == ExpeditionSituation.separando && existing != null && await current()) {
        return success(StartSeparationSuccess.create(createdCartRoute: existing, updatedSeparation: separation));
      }
      if (separation.situacao != ExpeditionSituation.aguardando) {
        return failure(StartSeparationFailure.separationNotInAwaitingStatus(separation.situacaoDescription));
      }
      int routeId;
      try {
        routeId = await command.start(
          company: params.codEmpresa,
          document: params.codOrigem,
          user: user.codUsuario,
          sector: user.codSetorEstoque ?? 0,
          validateAccess: current,
        );
      } catch (error, stack) {
        AppLogger.warning('Início sem recibo', tag: 'StartSeparationUseCase', error: error, stackTrace: stack);
        if (!await current()) return failure(DataFailure(message: 'Sessão alterada. Consulte a fila novamente.'));
        final (doc, route) = await (_findSeparation(params), _findExistingCartRoute(params)).wait;
        if (doc?.situacao == ExpeditionSituation.separando && route != null) {
          return failure(StartSeparationFailure.separationAlreadyStarted(route.codCarrinhoPercurso));
        }
        rethrow;
      }
      final (doc, route) = await (_findSeparation(params), _findExistingCartRoute(params)).wait;
      if (doc == null ||
          doc.situacao != ExpeditionSituation.separando ||
          route == null ||
          route.codCarrinhoPercurso != routeId ||
          (existing != null && existing.codCarrinhoPercurso != routeId) ||
          !await current()) {
        return failure(DataFailure(message: 'Início divergente. Confira a sessão e o percurso antes de continuar.'));
      }
      return success(StartSeparationSuccess.create(createdCartRoute: route, updatedSeparation: doc));
    } on AppFailure catch (e) {
      return Failure(e);
    } on DataError catch (e) {
      return failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      return failure(StartSeparationFailure.unknown(e.toString(), e));
    } catch (e) {
      // Bug J: catch generico para `Error`s (NullCheckOperator, etc.).
      return failure(StartSeparationFailure.unknown('Erro inesperado: $e', Exception(e.toString())));
    }
  }

  Future<SeparateModel?> _findSeparation(StartSeparationParams params) async {
    try {
      final separations = await _separateRepository.select(
        QueryBuilder().equals('CodEmpresa', params.codEmpresa).equals('CodSepararEstoque', params.codOrigem),
      );

      if (separations.isEmpty) return null;
      if (separations.length != 1 ||
          separations.single.codEmpresa != params.codEmpresa ||
          separations.single.codSepararEstoque != params.codOrigem) {
        throw DataFailure(message: 'Separação divergente ou duplicada. Recarregue o documento.');
      }
      return separations.single;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao buscar separação existente',
        tag: 'StartSeparationUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<ExpeditionCartRouteModel?> _findExistingCartRoute(StartSeparationParams params) async {
    try {
      final cartRoutes = await _cartRouteRepository.select(
        ExpeditionCartRouteQuery.activeByOrigin(
          codEmpresa: params.codEmpresa,
          origem: params.origem,
          codOrigem: params.codOrigem,
        ),
      );

      if (cartRoutes.length > 1) {
        throw DataFailure(message: 'Mais de um percurso aberto. Confira a separação antes de continuar.');
      }
      if (cartRoutes.isEmpty) return null;
      final route = cartRoutes.single;
      if (route.codEmpresa != params.codEmpresa ||
          route.codOrigem != params.codOrigem ||
          route.origem != params.origem ||
          route.codCarrinhoPercurso <= 0 ||
          route.dataFinalizacao != null ||
          (route.horaFinalizacao ?? "").trim().isNotEmpty ||
          route.situacao != ExpeditionCartSituation.emSeparacao) {
        throw DataFailure(message: 'Percurso divergente. Recarregue o documento.');
      }
      return route;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao buscar carrinho percurso existente',
        tag: 'StartSeparationUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
