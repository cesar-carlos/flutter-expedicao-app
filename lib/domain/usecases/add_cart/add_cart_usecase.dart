import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/usecases/base_usecase.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_success.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_failure.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_query.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_internship_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/core/utils/app_helper.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/results/index.dart';

class AddCartUseCase extends UseCase<AddCartSuccess, AddCartParams> {
  final BasicRepository<ExpeditionCartModel> _cartRepository;
  final BasicRepository<ExpeditionCartRouteModel> _cartRouteRepository;
  final BasicRepository<ExpeditionCartRouteInternshipModel> _cartRouteInternshipRepository;
  final BasicConsultationRepository<ExpeditionCartConsultationModel> _cartConsultationRepository;
  final BasicRepository<ExpeditionInternshipModel> _expeditionInternshipRepository;
  final UserSystemRepository _userSystemRepository;
  final BasicConsultationRepository<SeparateProgressConsultationModel> progress;
  final IUserSessionService _userSessionService;

  AddCartUseCase({
    required this.progress,
    required BasicRepository<ExpeditionCartModel> cartRepository,
    required BasicRepository<ExpeditionCartRouteModel> cartRouteRepository,
    required BasicRepository<ExpeditionCartRouteInternshipModel> cartRouteInternshipRepository,
    required BasicConsultationRepository<ExpeditionCartConsultationModel> cartConsultationRepository,
    required BasicRepository<ExpeditionInternshipModel> expeditionInternshipRepository,
    required UserSystemRepository userSystemRepository,
    required IUserSessionService userSessionService,
  }) : _cartRepository = cartRepository,
       _cartRouteRepository = cartRouteRepository,
       _cartRouteInternshipRepository = cartRouteInternshipRepository,
       _cartConsultationRepository = cartConsultationRepository,
       _expeditionInternshipRepository = expeditionInternshipRepository,
       _userSystemRepository = userSystemRepository,
       _userSessionService = userSessionService;

  @override
  Future<Result<AddCartSuccess>> call(AddCartParams params) async {
    try {
      if (!params.isValid) {
        final errors = params.validationErrors.join(', ');
        return failure(AddCartFailure.invalidParameters(errors));
      }

      if (params.scannedCart != null &&
          (params.scannedCart?.codEmpresa != params.codEmpresa ||
              params.scannedCart?.codCarrinho != params.codCarrinho)) {
        return failure(
          AddCartFailure.invalidParameters('O carrinho lido não corresponde à empresa ou ao código selecionado.'),
        );
      }
      final cartLookup = _findCartByCode(params.codEmpresa, params.codCarrinho);
      final routeLookup = _findRoute(params);
      final (user, cartsResult, internshipResult, routeResult) = await (
        _loadAndEnsureUserSystemModel(),
        cartLookup,
        _findInternship(params.origem),
        routeLookup,
      ).wait;

      if (user?.userSystemModel == null) {
        return failure(AddCartFailure.userNotAuthenticated());
      }

      final cartFailure = _failureFrom(cartsResult);
      if (cartFailure != null) {
        return cartFailure;
      }
      final cart = cartsResult.getOrNull()!;

      final situationResult = _validateCartSituation(cart);
      final situationFailure = _failureFrom(situationResult);
      if (situationFailure != null) {
        return situationFailure;
      }

      final routeFailure = _failureFrom(routeResult);
      if (routeFailure != null) {
        return routeFailure;
      }
      final resolvedCodCarrinhoPercurso = routeResult.getOrNull()!;

      final internshipFailure = _failureFrom(internshipResult);
      if (internshipFailure != null) {
        return internshipFailure;
      }
      final internshipCode = internshipResult.getOrNull()!;

      final cartRouteInternshipModel = _createCartRouteInternship(
        params,
        cart,
        user!.userSystemModel!,
        internshipCode,
        resolvedCodCarrinhoPercurso,
      );

      try {
        await _updateCartSituation(cart);
        final inserted = await _cartRouteInternshipRepository.insert(cartRouteInternshipModel);
        if (inserted.length != 1 ||
            inserted.single.codCarrinho != cart.codCarrinho ||
            inserted.single.codEmpresa != params.codEmpresa ||
            inserted.single.codOrigem != params.codOrigem ||
            inserted.single.origem != params.origem ||
            inserted.single.codCarrinhoPercurso != resolvedCodCarrinhoPercurso ||
            inserted.single.situacao != ExpeditionSituation.separando) {
          throw DataFailure(message: 'Estágio divergente após inclusão.');
        }
      } catch (e) {
        return await _reviewOpening(params, resolvedCodCarrinhoPercurso, e);
      }

      return success(
        AddCartSuccess(
          addedCart: cart,
          message: 'Carrinho ${cart.codCarrinho} adicionado com sucesso à separação',
          codCarrinhoPercurso: resolvedCodCarrinhoPercurso,
        ),
      );
    } catch (e) {
      return failure(AddCartFailure.repositoryError(e));
    }
  }

  Result<AddCartSuccess>? _failureFrom<T extends Object>(Result<T> result) {
    if (result.isSuccess()) {
      return null;
    }
    final error = result.exceptionOrNull();
    if (error is AppFailure) {
      return Failure(error);
    }
    return failure(AddCartFailure.repositoryError(error));
  }

  Future<Result<AddCartSuccess>> _reviewOpening(AddCartParams p, int route, Object error) async {
    AppLogger.warning('Inclusão do carrinho sem confirmação', tag: 'AddCartUseCase', error: error);
    try {
      final (cart, stages, current) = await (
        _findCartByCode(p.codEmpresa, p.codCarrinho),
        _cartRouteInternshipRepository.select(
          QueryBuilder()
            ..equals('CodEmpresa', p.codEmpresa)
            ..equals('CodCarrinhoPercurso', route)
            ..equals('CodCarrinho', p.codCarrinho)
            ..equals('Situacao', ExpeditionSituation.separando.code),
        ),
        _findRoute(p),
      ).wait;
      if (cart.isSuccess() && current.getOrNull() == route && stages.isEmpty) {
        return failure(
          AddCartFailure.repositoryError(
            'Inclusão não confirmada. Confira o cadastro e o percurso antes de tentar novamente.',
          ),
        );
      }
    } catch (e, stack) {
      AppLogger.warning('Falha ao reler a abertura', tag: 'AddCartUseCase', error: e, stackTrace: stack);
    }
    return failure(
      AddCartFailure.repositoryError(
        'Confira a separação e o uso atual do carrinho antes de prosseguir. ${AppFailure.forUser(error)}',
      ),
    );
  }

  Future<AppUser?> _loadAndEnsureUserSystemModel() async {
    try {
      var user = await _userSessionService.loadUserSession();

      if (user == null) {
        return null;
      }

      if (user.userSystemModel != null) {
        return user;
      }

      if (user.codUsuario == null) {
        return user;
      }

      try {
        final userSystemModel = await _userSystemRepository.getUserById(user.codUsuario!);

        if (userSystemModel != null) {
          user = user.copyWith(userSystemModel: userSystemModel);

          await _userSessionService.saveUserSession(user);
        }
      } catch (e, stackTrace) {
        AppLogger.warning(
          'Erro ao carregar userSystemModel ou salvar sessão',
          tag: 'AddCartUseCase',
          error: e,
          stackTrace: stackTrace,
        );
      }

      return user;
    } catch (e, stackTrace) {
      AppLogger.warning('Erro ao carregar sessão do usuário', tag: 'AddCartUseCase', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  Future<Result<ExpeditionCartConsultationModel>> _findCartByCode(int company, int codCarrinho) async {
    try {
      final carts = await _cartConsultationRepository.selectConsultation(
        QueryBuilder().equals('CodEmpresa', company).equals('CodCarrinho', codCarrinho),
      );

      if (carts.isEmpty) {
        return failure(AddCartFailure.cartNotFound(codCarrinho.toString()));
      }

      if (carts.length != 1 || carts.single.codEmpresa != company || carts.single.codCarrinho != codCarrinho) {
        return failure(AddCartFailure.invalidParameters('Carrinho divergente. Recarregue a separação.'));
      }
      return success(carts.single);
    } catch (e) {
      return failure(AddCartFailure.repositoryError(e));
    }
  }

  Result<bool> _validateCartSituation(ExpeditionCartConsultationModel cart) {
    if (cart.situacao != ExpeditionCartSituation.liberado) {
      return failure(AddCartFailure.invalidSituation(cart.situacaoDescription));
    }
    return success(true);
  }

  Future<Result<int>> _findRoute(AddCartParams params) async {
    try {
      if (params.origem == ExpeditionOrigem.separacaoEstoque) {
        final (cartRouteModels, documents) = await (
          _cartRouteRepository.select(
            ExpeditionCartRouteQuery.activeByOrigin(
              codEmpresa: params.codEmpresa,
              origem: params.origem,
              codOrigem: params.codOrigem,
            ),
          ),
          progress.selectConsultation(
            QueryBuilder()
              ..equals('CodEmpresa', params.codEmpresa)
              ..equals('CodSepararEstoque', params.codOrigem),
          ),
        ).wait;
        if (documents.length != 1 ||
            documents.single.codEmpresa != params.codEmpresa ||
            documents.single.codSepararEstoque != params.codOrigem ||
            documents.single.situacao != ExpeditionSituation.separando) {
          return failure(AddCartFailure.invalidParameters('A separação não está aberta. Recarregue o documento.'));
        }
        if (cartRouteModels.isEmpty) {
          return failure(AddCartFailure.routeNotFound('separacaoEstoque'));
        }

        if (cartRouteModels.length != 1 ||
            cartRouteModels.single.codEmpresa != params.codEmpresa ||
            cartRouteModels.single.codOrigem != params.codOrigem ||
            cartRouteModels.single.origem != params.origem ||
            cartRouteModels.single.situacao != ExpeditionCartSituation.emSeparacao ||
            (params.codCarrinhoPercurso != null &&
                params.codCarrinhoPercurso != cartRouteModels.single.codCarrinhoPercurso)) {
          return failure(AddCartFailure.invalidParameters('Percurso alterado ou duplicado. Recarregue a separação.'));
        }
        return success(cartRouteModels.single.codCarrinhoPercurso);
      }

      if (params.origem == ExpeditionOrigem.compraMercadoria) {
        final cartRouteInternshipModels = await _cartRouteInternshipRepository.select(
          QueryBuilder()
              .equals('CodEmpresa', params.codEmpresa)
              .equals('CodOrigem', params.codOrigem)
              .equals('Origem', params.origem.code),
        );

        if (cartRouteInternshipModels.isEmpty) {
          return failure(AddCartFailure.routeNotFound('compraMercadoria'));
        }

        return success(cartRouteInternshipModels.first.codCarrinhoPercurso);
      }

      return failure(AddCartFailure.routeNotFound(params.origem.code));
    } catch (e) {
      return failure(AddCartFailure.repositoryError(e));
    }
  }

  Future<void> _updateCartSituation(ExpeditionCartConsultationModel cart) async {
    final updated = await _cartRepository.update(cart.toCartModel(situacao: ExpeditionCartSituation.emSeparacao));
    if (updated.length != 1 ||
        updated.single.codEmpresa != cart.codEmpresa ||
        updated.single.codCarrinho != cart.codCarrinho ||
        updated.single.situacao != ExpeditionCartSituation.emSeparacao) {
      throw DataFailure(message: 'Não foi possível confirmar a reserva do carrinho.');
    }
  }

  Future<Result<int>> _findInternship(ExpeditionOrigem origem) async {
    try {
      final internshipModels = await _expeditionInternshipRepository.select(
        QueryBuilder().equals('Origem', origem.code),
      );

      if (internshipModels.isEmpty) {
        return failure(AddCartFailure.generic('Estágio não encontrado'));
      }

      return success(internshipModels.first.codPercursoEstagio);
    } catch (e) {
      return failure(AddCartFailure.repositoryError(e));
    }
  }

  ExpeditionCartRouteInternshipModel _createCartRouteInternship(
    AddCartParams params,
    ExpeditionCartConsultationModel cart,
    UserSystemModel userSystem,
    int internshipCode,
    int codCarrinhoPercurso,
  ) {
    final now = DateTime.now();

    return ExpeditionCartRouteInternshipModel(
      codEmpresa: params.codEmpresa,
      codCarrinhoPercurso: codCarrinhoPercurso,
      item: '00000',
      origem: params.origem,
      codOrigem: params.codOrigem,
      codPercursoEstagio: internshipCode,
      codCarrinho: cart.codCarrinho,
      situacao: ExpeditionSituation.separando,
      dataInicio: now,
      horaInicio: AppHelper.formatTime(now),
      codUsuarioInicio: userSystem.codUsuario,
      nomeUsuarioInicio: userSystem.nomeUsuario,
    );
  }
}
