import 'package:data7_expedicao/core/utils/app_helper.dart';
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
  final BasicRepository<SeparateModel> _separateRepository;
  final BasicRepository<ExpeditionCartRouteModel> _cartRouteRepository;
  final IUserSessionService _userSessionService;

  StartSeparationUseCase({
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

      await _verifyUserSession();

      final separation = await _findSeparation(params);
      if (separation == null) {
        return failure(
          StartSeparationFailure.separationNotFound(params.codEmpresa, params.origem.code, params.codOrigem),
        );
      }

      if (separation.situacao != ExpeditionSituation.aguardando) {
        return failure(StartSeparationFailure.separationNotInAwaitingStatus(separation.situacaoDescription));
      }

      final existingCartRoute = await _findExistingCartRoute(params);
      if (existingCartRoute != null) {
        return failure(StartSeparationFailure.separationAlreadyStarted(existingCartRoute.codCarrinhoPercurso));
      }

      return await _executeTransactionalOperation(params, separation);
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

  Future<void> _verifyUserSession() async {
    final appUser = await _userSessionService.loadUserSession();
    if (appUser?.userSystemModel == null) {
      throw Exception('Usuário não autenticado');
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

  Future<Result<StartSeparationSuccess>> _executeTransactionalOperation(
    StartSeparationParams params,
    SeparateModel separation,
  ) async {
    ExpeditionCartRouteModel? created;
    try {
      final routes = await _cartRouteRepository.insert(_createCartRoute(params));
      if (routes.length != 1 ||
          routes.single.codCarrinhoPercurso <= 0 ||
          routes.single.codEmpresa != params.codEmpresa ||
          routes.single.origem != params.origem ||
          routes.single.codOrigem != params.codOrigem ||
          routes.single.situacao != ExpeditionCartSituation.emSeparacao) {
        throw DataFailure(message: 'Percurso não confirmado.');
      }
      created = routes.single;
      final updated = await _separateRepository.update(separation.copyWith(situacao: ExpeditionSituation.separando));
      if (updated.length != 1 ||
          updated.single.codEmpresa != params.codEmpresa ||
          updated.single.codSepararEstoque != params.codOrigem ||
          updated.single.situacao != ExpeditionSituation.separando) {
        throw DataFailure(message: 'Início de separação não confirmado.');
      }
      return success(StartSeparationSuccess.create(createdCartRoute: created, updatedSeparation: updated.single));
    } catch (error, stack) {
      AppLogger.warning(
        'Reconsultando início da separação',
        tag: 'StartSeparationUseCase',
        error: error,
        stackTrace: stack,
      );
      final (current, route) = await (_findSeparation(params), _findExistingCartRoute(params)).wait;
      if (route != null && current != null && current.situacao == ExpeditionSituation.separando) {
        if (created?.codCarrinhoPercurso == route.codCarrinhoPercurso) {
          return success(StartSeparationSuccess.create(createdCartRoute: route, updatedSeparation: current));
        }
        return failure(StartSeparationFailure.separationAlreadyStarted(route.codCarrinhoPercurso));
      }
      return failure(
        DataFailure(
          message:
              'Início não confirmado. Confira o percurso e a separação antes de continuar. ${AppFailure.forUser(error)}',
        ),
      );
    }
  }

  ExpeditionCartRouteModel _createCartRoute(StartSeparationParams params) {
    final now = DateTime.now();

    return ExpeditionCartRouteModel(
      codEmpresa: params.codEmpresa,
      codCarrinhoPercurso: 0,
      origem: params.origem,
      codOrigem: params.codOrigem,
      situacao: ExpeditionCartSituation.emSeparacao,
      dataInicio: now,
      horaInicio: AppHelper.formatTime(now),
      dataFinalizacao: null,
      horaFinalizacao: null,
    );
  }
}
