import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:uuid/uuid.dart';
import 'package:data7_expedicao/domain/models/separation_finalization.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/save_separation/save_separation_params.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/save_separation/save_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/save_separation/save_separation_failure.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_query.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';

class SaveSeparationUseCase {
  final EditPermission? beginEdit;
  final BasicConsultationRepository<SeparateProgressConsultationModel> _separateProgressRepository;
  final BasicRepository<ExpeditionCartRouteModel> _cartRouteRepository;
  final BasicRepository<SeparateModel> _separateRepository;

  final CheckPendingCart? checkPending;
  final ISeparationFinalizationRepository finalizations;
  final _busy = <(int, int)>{};
  final _pending = <(int, int), SeparationCommand>{};

  SaveSeparationUseCase({
    this.beginEdit,
    this.checkPending,
    required this.finalizations,
    required BasicConsultationRepository<SeparateProgressConsultationModel> separateProgressRepository,
    required BasicRepository<ExpeditionCartRouteModel> cartRouteRepository,
    required BasicRepository<SeparateModel> separateRepository,
  }) : _separateProgressRepository = separateProgressRepository,
       _cartRouteRepository = cartRouteRepository,
       _separateRepository = separateRepository;

  Future<Result<SaveSeparationSuccess>> call(SaveSeparationParams params) async {
    final key = (params.codEmpresa, params.codSepararEstoque);
    if (!_busy.add(key)) return failure(BusinessFailure.invalidState('Finalização já em andamento.'));
    try {
      if (!params.isValid) {
        final errors = params.validationErrors;
        return failure(ValidationFailure.fromErrors(errors));
      }

      final session = finalizations.session;
      if (session == null || session.isEmpty) {
        return failure(DataFailure(message: 'Sem conexão para finalizar a separação.'));
      }
      final pending = _pending[key];
      if (pending != null) return await _verify(params, pending, null);
      final allowed = beginEdit?.call(key.$1, key.$2);
      final separateModel = await _findSeparateModel(params);
      if (separateModel == null) {
        return failure(
          DataFailure.notFound(
            'Separação para CodEmpresa: ${params.codEmpresa}, CodSepararEstoque: ${params.codSepararEstoque}',
          ),
        );
      }

      if (separateModel.situacao.code != ExpeditionSituation.separando.code) {
        return failure(
          BusinessFailure.invalidState(
            'Separação deve estar com situação "SEPARANDO", mas está: ${separateModel.situacao.description}',
          ),
        );
      }

      if (!const {'OB', 'CP'}.contains(separateModel.origem.code)) {
        return failure(BusinessFailure.invalidState('Origem inválida para finalizar a separação.'));
      }
      final separateProgress = await _findSeparateProgress(params);
      if (separateProgress == null) {
        return failure(
          DataFailure.notFound(
            'Progresso da separação para CodEmpresa: ${params.codEmpresa}, CodSepararEstoque: ${params.codSepararEstoque}',
          ),
        );
      }

      if (separateProgress.origem != separateModel.origem || separateProgress.codOrigem != separateModel.codOrigem) {
        return failure(DataFailure(message: 'Origem divergente no progresso da separação.'));
      }
      final validationResult = _validateSeparationProgress(separateProgress);
      if (validationResult != null) {
        return failure(BusinessFailure.invalidState(validationResult.message));
      }

      final cartRoute = await _findCartRoute(params);
      if (cartRoute == null) {
        return failure(
          DataFailure.notFound(
            'Carrinho percurso para CodEmpresa: ${params.codEmpresa}, CodOrigem: ${params.codSepararEstoque}, Origem: ${ExpeditionOrigem.separacaoEstoque.code}',
          ),
        );
      }

      if (cartRoute.codEmpresa != key.$1 ||
          cartRoute.codOrigem != key.$2 ||
          cartRoute.origem.code != 'SE' ||
          cartRoute.codCarrinhoPercurso <= 0 ||
          cartRoute.situacao != ExpeditionCartSituation.emSeparacao ||
          cartRoute.dataFinalizacao != null ||
          (cartRoute.horaFinalizacao?.trim().isNotEmpty ?? false)) {
        return failure(BusinessFailure.invalidState('Percurso divergente ou encerrado.'));
      }
      await checkPending?.call(key.$1, key.$2);
      if (allowed?.call() == false) {
        return failure(BusinessFailure.invalidState('Separação alterada. Consulte novamente.'));
      }
      final command = (
        company: key.$1,
        document: key.$2,
        route: cartRoute.codCarrinhoPercurso,
        user: params.codUsuario,
        operation: const Uuid().v4(),
      );
      _pending[key] = command;
      SeparationFinalization? receipt;
      Object? error;
      try {
        receipt = await finalizations.finish(command, session);
      } catch (e, stack) {
        error = e;
        AppLogger.warning(
          'Finalização sem confirmação. Consultando o recibo.',
          tag: 'SaveSeparationUseCase',
          error: e,
          stackTrace: stack,
        );
      }
      return await _verify(params, command, receipt, error: error);
    } on AppFailure catch (e) {
      return failure(e);
    } on DataError catch (e) {
      return failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      return failure(UnknownFailure.fromException(e));
    } catch (e) {
      // Bug L: catch generico para `Error`s (NullCheckOperator, etc.).
      return failure(UnknownFailure(message: 'Erro inesperado: $e'));
    } finally {
      _busy.remove(key);
    }
  }

  Future<SeparateModel?> _findSeparateModel(SaveSeparationParams params) async {
    try {
      final query = QueryBuilder()
        ..equals('CodEmpresa', params.codEmpresa)
        ..equals('CodSepararEstoque', params.codSepararEstoque);

      final separateModels = await _separateRepository.select(query);
      if (separateModels.isEmpty) return null;
      if (separateModels.length != 1 ||
          separateModels.single.codEmpresa != params.codEmpresa ||
          separateModels.single.codSepararEstoque != params.codSepararEstoque) {
        throw DataFailure(message: 'Identificação da separação divergente.');
      }
      return separateModels.single;
    } catch (e, stackTrace) {
      AppLogger.error('Erro ao buscar separação', tag: 'SaveSeparationUseCase', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<SeparateProgressConsultationModel?> _findSeparateProgress(SaveSeparationParams params) async {
    try {
      final query = QueryBuilder()
        ..equals('CodEmpresa', params.codEmpresa)
        ..equals('CodSepararEstoque', params.codSepararEstoque);

      final separateProgresses = await _separateProgressRepository.selectConsultation(query);
      if (separateProgresses.isEmpty) return null;
      if (separateProgresses.length != 1 ||
          separateProgresses.single.codEmpresa != params.codEmpresa ||
          separateProgresses.single.codSepararEstoque != params.codSepararEstoque) {
        throw DataFailure(message: 'Identificação da separação divergente.');
      }
      return separateProgresses.single;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao buscar progresso de separação',
        tag: 'SaveSeparationUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  SaveSeparationFailure? _validateSeparationProgress(SeparateProgressConsultationModel separateProgress) {
    if (!separateProgress.processoSeparacao) {
      return SaveSeparationFailure.processoInativo();
    }

    if (separateProgress.situacao != ExpeditionSituation.separando) {
      return SaveSeparationFailure.situacaoNotSeparando(separateProgress.situacao.description);
    }

    return null;
  }

  Future<ExpeditionCartRouteModel?> _findCartRoute(SaveSeparationParams params) async {
    try {
      final query = ExpeditionCartRouteQuery.activeByOrigin(
        codEmpresa: params.codEmpresa,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: params.codSepararEstoque,
      );

      final cartRoutes = await _cartRouteRepository.select(query);
      if (cartRoutes.length > 1) {
        throw DataFailure(message: 'Mais de um percurso aberto. Confira a separação antes de continuar.');
      }
      return cartRoutes.isNotEmpty ? cartRoutes.single : null;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao buscar carrinho percurso',
        tag: 'SaveSeparationUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<Result<SaveSeparationSuccess>> _verify(
    SaveSeparationParams params,
    SeparationCommand command,
    SeparationFinalization? received, {
    Object? error,
  }) async {
    final key = (command.company, command.document);
    final (doc, paths, receipt) = await (
      _findSeparateModel(params),
      _cartRouteRepository.select(
        QueryBuilder()
          ..equals('CodEmpresa', command.company)
          ..equals('CodCarrinhoPercurso', command.route),
      ),
      received == null ? finalizations.receipt(command.company, command.document) : Future.value(received),
    ).wait;
    if (doc == null || paths.length != 1) {
      return failure(DataFailure(message: 'Documento ou percurso ausente ou ambíguo. Recarregue a separação.'));
    }
    final route = paths.single;
    if (receipt != null &&
        receipt.command.route == command.route &&
        receipt.matches(doc.codEmpresa, doc.codSepararEstoque, doc.situacao.code, doc.origem.code, route)) {
      _pending.remove(key);
      if (receipt.command != command || command.user != params.codUsuario) {
        return failure(
          BusinessFailure.invalidState('Separação já finalizada por outra operação. Recarregue o documento.'),
        );
      }
      return success(SaveSeparationSuccess.create(updatedCartRoute: route, message: doc.situacao.description));
    }
    if (receipt == null &&
        doc.situacao == ExpeditionSituation.separando &&
        route.codEmpresa == command.company &&
        route.codCarrinhoPercurso == command.route &&
        route.origem.code == 'SE' &&
        route.codOrigem == command.document &&
        route.situacao == ExpeditionCartSituation.emSeparacao &&
        route.dataFinalizacao == null &&
        (route.horaFinalizacao?.trim().isEmpty ?? true)) {
      _pending.remove(key);
    }
    return failure(
      DataFailure(message: 'Finalização não confirmada. Confira a separação e o percurso. ${error ?? ""}'),
    );
  }
}
