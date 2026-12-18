import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/domain/models/cart_reconciliation_failure.dart';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_save_repository.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_query_fields.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_failure.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

class SaveSeparationCartUseCase {
  final EditPermission? beginEdit;
  final int Function()? generation;
  final CheckPendingCart? checkPending;
  final ICartSaveRepository repository;
  final _saving = <(int, int, String)>{};
  final StockShortagePendingGuard? shortageGuard;
  final BasicRepository<ExpeditionCartRouteInternshipModel> _cartRouteInternshipRepository;
  final BasicConsultationRepository<SeparationItemConsultationModel> _separationItemRepository;
  final BasicConsultationRepository<SeparateItemConsultationModel> _separateItemRepository;
  final BasicConsultationRepository<SeparateProgressConsultationModel> _separateProgressRepository;
  final BasicRepository<ExpeditionCartModel> _cartRepository;
  final IUserSessionService _userSessionService;

  final ReadCartVersion? version;
  SaveSeparationCartUseCase({
    this.beginEdit,
    this.version,
    this.generation,
    this.checkPending,
    required this.repository,
    this.shortageGuard,
    required BasicRepository<ExpeditionCartRouteInternshipModel> cartRouteInternshipRepository,
    required BasicConsultationRepository<SeparationItemConsultationModel> separationItemConsultationRepository,
    required BasicConsultationRepository<SeparateItemConsultationModel> separateItemRepository,
    required BasicConsultationRepository<SeparateProgressConsultationModel> separateProgressRepository,
    required BasicRepository<ExpeditionCartModel> cartRepository,
    required IUserSessionService userSessionService,
  }) : _cartRouteInternshipRepository = cartRouteInternshipRepository,
       _separationItemRepository = separationItemConsultationRepository,
       _separateItemRepository = separateItemRepository,
       _separateProgressRepository = separateProgressRepository,
       _userSessionService = userSessionService,
       _cartRepository = cartRepository;

  Future<Result<SaveSeparationCartSuccess>> call(
    SaveSeparationCartParams params, {
    required ConfirmCartSave confirm,
  }) async {
    final key = (params.codEmpresa, params.codCarrinhoPercurso, params.itemCarrinhoPercurso);
    if (!_saving.add(key)) return Failure(SaveSeparationCartFailure(message: 'Salvamento em andamento.'));
    try {
      return await _save(params, confirm);
    } finally {
      _saving.remove(key);
    }
  }

  Future<Result<SaveSeparationCartSuccess>> _save(SaveSeparationCartParams params, ConfirmCartSave confirm) async {
    try {
      if (!params.isValid) {
        final errors = params.validationErrors.join(', ');
        AppLogger.warning('Parâmetros inválidos ao salvar carrinho: $errors', tag: 'SaveSeparationCartUseCase');
        return Failure(SaveSeparationCartFailure.unexpected('Parâmetros inválidos: $errors'));
      }

      AppLogger.debug(
        'Iniciando salvamento de carrinho: codCarrinhoPercurso=${params.codCarrinhoPercurso}, item=${params.itemCarrinhoPercurso}',
        tag: 'SaveSeparationCartUseCase',
      );

      final allowed = beginEdit?.call(params.codEmpresa, params.codSepararEstoque);
      final initial = generation?.call();
      final appUser = await _userSessionService.loadUserSession();
      if (appUser?.userSystemModel == null) {
        AppLogger.warning('Usuário não autenticado ao salvar carrinho', tag: 'SaveSeparationCartUseCase');
        return Failure(SaveSeparationCartFailure.userNotAuthenticated());
      }

      await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque);
      await checkPending?.call(params.codEmpresa, params.codSepararEstoque);
      final editVersion = await version?.call((
        company: params.codEmpresa,
        document: params.codSepararEstoque,
        cart: params.codCarrinho,
        route: params.codCarrinhoPercurso,
        item: params.itemCarrinhoPercurso,
      ));
      final (separateProgress, itemsSeparation, cartRouteInternship) = await _wait3(
        _findSeparateProgress(params),
        _findItemsSeparation(params.codEmpresa, params.codCarrinhoPercurso, params.itemCarrinhoPercurso),
        _latestOriginalStage(params),
      );

      if (separateProgress == null) {
        AppLogger.warning(
          'Separação não encontrada: codEmpresa=${params.codEmpresa}, codSepararEstoque=${params.codSepararEstoque}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.separationNotFound());
      }

      if (separateProgress.codEmpresa != params.codEmpresa ||
          separateProgress.codSepararEstoque != params.codSepararEstoque ||
          separateProgress.situacao != ExpeditionSituation.separando) {
        AppLogger.warning(
          'Separação não está em situação SEPARANDO: ${separateProgress.situacao.description}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.invalidSeparationStatus(separateProgress.situacao.description));
      }

      if (itemsSeparation.isEmpty) {
        AppLogger.warning(
          'Nenhum item encontrado para o carrinho: codCarrinhoPercurso=${params.codCarrinhoPercurso}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.noItems());
      }

      if (itemsSeparation.any((item) => item.situacao == ExpeditionItemSituation.finalizado)) {
        return Failure(
          SaveSeparationCartFailure(code: '50092', message: 'Leitura FN em estágio aberto. Revise o carrinho.'),
        );
      }
      final hasSeparatedItems = itemsSeparation.any(
        (item) =>
            item.situacao == ExpeditionItemSituation.separado || item.situacao == ExpeditionItemSituation.quebraEstoque,
      );

      if (!hasSeparatedItems) {
        AppLogger.warning(
          'Nenhum item foi separado no carrinho: codCarrinhoPercurso=${params.codCarrinhoPercurso}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.noSeparatedItems());
      }

      if (cartRouteInternship == null) {
        return Failure(
          SaveSeparationCartFailure(
            code: '50092',
            message: 'Histórico divergente ou ambíguo. Confira o último uso do carrinho e reabra a separação.',
          ),
        );
      }
      if (cartRouteInternship.situacao != ExpeditionSituation.separando) {
        AppLogger.warning(
          'Carrinho percurso não está em situação SEPARANDO: ${cartRouteInternship.situacao.description}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.invalidStatus(cartRouteInternship));
      }

      AppLogger.debug('Validando quantidades separadas antes de salvar carrinho', tag: 'SaveSeparationCartUseCase');

      final (validationResult, cartModel) = await _wait2(
        _validateSeparatedQuantities(params, itemsSeparation),
        _findCart(params.codEmpresa, cartRouteInternship.codCarrinho),
      );

      if (validationResult != null) {
        AppLogger.warning(
          'Validação de quantidades falhou: ${validationResult.message}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(validationResult);
      }
      if (cartModel == null ||
          cartModel.codEmpresa != params.codEmpresa ||
          cartModel.codCarrinho != params.codCarrinho) {
        AppLogger.warning(
          'Carrinho não encontrado: codCarrinho=${cartRouteInternship.codCarrinho}',
          tag: 'SaveSeparationCartUseCase',
        );
        return Failure(SaveSeparationCartFailure.cartNotFound());
      }

      final active = List<SeparationItemConsultationModel>.unmodifiable(
        itemsSeparation.where((row) => row.situacao != ExpeditionItemSituation.cancelado),
      );
      if (active.length > 99999) {
        return Failure(SaveSeparationCartFailure(message: 'Limite de 99.999 itens excedido.'));
      }
      final ids = <String>{};
      for (final row in active) {
        if (row.codEmpresa != params.codEmpresa ||
            row.codSepararEstoque != params.codSepararEstoque ||
            row.codCarrinho != params.codCarrinho ||
            row.codCarrinhoPercurso != params.codCarrinhoPercurso ||
            row.itemCarrinhoPercurso != params.itemCarrinhoPercurso ||
            !ids.add(row.item) ||
            !RegExp(r'^\d{5}$').hasMatch(row.item) ||
            row.item == '00000' ||
            row.codProduto <= 0 ||
            !const {'SP', 'QE'}.contains(row.situacao.code) ||
            row.codSeparador <= 0 ||
            row.codUnidadeMedida.trim().isEmpty ||
            !row.exactQuantity.isPositive) {
          return Failure(SaveSeparationCartFailure(message: 'Dados divergentes. Recarregue os itens antes de salvar.'));
        }
      }
      final user = appUser!.userSystemModel!;
      if (user.codUsuario <= 0) return Failure(SaveSeparationCartFailure.userNotAuthenticated());
      final shortages = active.where((row) => row.situacao == ExpeditionItemSituation.quebraEstoque).length;
      if (editVersion != null && await version!(editKey(cartRouteInternship)) != editVersion) {
        return Failure(
          SaveSeparationCartFailure(code: '50092', message: 'Carrinho alterado durante a consulta. Recarregue.'),
        );
      }
      if (!await confirm(active.length - shortages, shortages)) {
        return Failure(SaveSeparationCartFailure(code: 'SAVE_CANCELLED', message: 'Finalização cancelada.'));
      }
      if (editVersion != null && await version!(editKey(cartRouteInternship)) != editVersion) {
        return Failure(
          SaveSeparationCartFailure(code: '50092', message: 'Carrinho alterado durante a confirmação. Recarregue.'),
        );
      }
      if ((await _userSessionService.loadUserSession())?.userSystemModel?.codUsuario != user.codUsuario) {
        return Failure(SaveSeparationCartFailure(message: 'Operador alterado. Confirme novamente.'));
      }
      await shortageGuard?.ensureResolved(params.codEmpresa, params.codSepararEstoque);
      if (allowed?.call() == false || initial != generation?.call()) {
        return Failure(
          SaveSeparationCartFailure(message: 'Sessão alterada. Recarregue o carrinho e confirme novamente.'),
        );
      }
      try {
        await repository.save(cartRouteInternship, user.codUsuario, active, version: editVersion);
      } catch (error, stack) {
        final failure = AppFailure.fromCaught(error);
        AppLogger.warning(
          'Falha no salvamento transacional',
          tag: 'SaveSeparationCartUseCase',
          error: error,
          stackTrace: stack,
        );
        return await _reconcile(params, active, user.codUsuario, failure);
      }
      ExpeditionCartRouteInternshipModel? confirmed;
      try {
        final (stage, progress) = await (
          _findCartRouteInternship(params.codEmpresa, params.codCarrinhoPercurso, params.itemCarrinhoPercurso),
          _findSeparateProgress(params),
        ).wait;
        if (stage != null &&
            _matches(stage, params) &&
            progress?.codEmpresa == params.codEmpresa &&
            progress?.codSepararEstoque == params.codSepararEstoque &&
            stage.situacao == ExpeditionSituation.separado &&
            stage.codUsuarioFinalizacao == user.codUsuario) {
          confirmed = stage;
        }
      } catch (error, stack) {
        AppLogger.warning(
          'Salvamento confirmado, falha ao atualizar dados do estágio',
          tag: 'SaveSeparationCartUseCase',
          error: error,
          stackTrace: stack,
        );
      }
      if (confirmed == null) {
        return Failure(
          SaveSeparationCartFailure(
            code: 'SAVE_UNCONFIRMED',
            message:
                'O servidor confirmou o salvamento, mas a releitura não confirmou o estado. Não repita. Confira o carrinho.',
          ),
        );
      }
      return Success(
        SaveSeparationCartSuccess(
          cart: confirmed,
          dataFinalizacao: confirmed.dataFinalizacao,
          horaFinalizacao: confirmed.horaFinalizacao,
          codUsuarioFinalizacao: user.codUsuario,
          nomeUsuarioFinalizacao: confirmed.nomeUsuarioFinalizacao ?? user.nomeUsuario,
        ),
      );
    } catch (e, stackTrace) {
      if (e is AppFailure && const {'CART_PENDING', '50090', '50091', '50092'}.contains(e.code)) {
        return Failure(SaveSeparationCartFailure(code: e.code, message: e.message));
      }
      AppLogger.error(
        'Erro inesperado ao salvar carrinho',
        tag: 'SaveSeparationCartUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      return Failure(SaveSeparationCartFailure.unexpected(e));
    }
  }

  Future<ExpeditionCartModel?> _findCart(int codEmpresa, int codCarrinho) async {
    final query = QueryBuilder()
      ..equals(SaveCartQueryFields.codEmpresa, codEmpresa.toString())
      ..equals(SaveCartQueryFields.codCarrinho, codCarrinho.toString());

    final carts = await _cartRepository.select(query);
    if (carts.isEmpty) return null;
    return carts.single;
  }

  Future<ExpeditionCartRouteInternshipModel?> _findCartRouteInternship(
    int codEmpresa,
    int codCarrinhoPercurso,
    String item,
  ) async {
    final query = QueryBuilder()
      ..equals(SaveCartQueryFields.codEmpresa, codEmpresa.toString())
      ..equals(SaveCartQueryFields.codCarrinhoPercurso, codCarrinhoPercurso.toString())
      ..equals(SaveCartQueryFields.item, item);

    final cartRoutes = await _cartRouteInternshipRepository.select(query);
    if (cartRoutes.isEmpty) return null;
    return cartRoutes.single;
  }

  Future<List<SeparationItemConsultationModel>> _findItemsSeparation(
    int codEmpresa,
    int codCarrinhoPercurso,
    String itemCarrinhoPercurso,
  ) async {
    final query = QueryBuilder()
      ..equals(SaveCartQueryFields.codEmpresa, codEmpresa.toString())
      ..equals(SaveCartQueryFields.codCarrinhoPercurso, codCarrinhoPercurso.toString())
      ..equals(SaveCartQueryFields.itemCarrinhoPercurso, itemCarrinhoPercurso)
      ..allRows(thenBy: ['CodProduto']);

    final items = await _separationItemRepository.selectConsultation(query);
    return items;
  }

  Future<SeparateProgressConsultationModel?> _findSeparateProgress(SaveSeparationCartParams params) async {
    final query = QueryBuilder()
      ..equals(SaveCartQueryFields.codEmpresa, params.codEmpresa.toString())
      ..equals(SaveCartQueryFields.codSepararEstoque, params.codSepararEstoque.toString());

    final separateProgresses = await _separateProgressRepository.selectConsultation(query);
    if (separateProgresses.isEmpty) return null;
    return separateProgresses.single;
  }

  bool _matches(ExpeditionCartRouteInternshipModel stage, SaveSeparationCartParams p) =>
      stage.codUsuarioInicio == p.codUsuarioInicio &&
      stage.codEmpresa == p.codEmpresa &&
      stage.codCarrinho == p.codCarrinho &&
      stage.codCarrinhoPercurso == p.codCarrinhoPercurso &&
      stage.item == p.itemCarrinhoPercurso &&
      stage.origem.code == 'SE' &&
      stage.codOrigem == p.codSepararEstoque;

  Future<ExpeditionCartRouteInternshipModel?> _latestOriginalStage(SaveSeparationCartParams p) =>
      CartStageHistory.latest<ExpeditionCartRouteInternshipModel>(
        company: p.codEmpresa,
        cart: p.codCarrinho,
        load: _cartRouteInternshipRepository.select,
        matches: (stage) => _matches(stage, p),
      );

  Future<Result<SaveSeparationCartSuccess>> _reconcile(
    SaveSeparationCartParams p,
    List<SeparationItemConsultationModel> sent,
    int user,
    AppFailure failure,
  ) async {
    final reason = switch (failure) {
      CartReconciliationFailure() => failure.message,
      _ => switch (failure.code) {
        'CART_PENDING' => failure.message,
        'INVALID_PAYLOAD' => 'Confira os itens e quantidades enviados ao servidor.',
        '50090' => 'Confira o vínculo, a situação e a autorização do carrinho.',
        '50091' => 'Confira as quantidades físicas e as faltas.',
        '50092' => 'O carrinho foi alterado. Confira os itens e confirme novamente.',
        'NOT_FOUND' => 'Servidor sem suporte ao salvamento transacional. Verifique a versão.',
        _ => null,
      },
    };
    try {
      final (stage, rows, progress, cart) = await (
        _latestOriginalStage(p),
        _findItemsSeparation(p.codEmpresa, p.codCarrinhoPercurso, p.itemCarrinhoPercurso),
        _findSeparateProgress(p),
        _findCart(p.codEmpresa, p.codCarrinho),
      ).wait;
      final active = rows.where((r) => r.situacao != ExpeditionItemSituation.cancelado).toList();
      final byId = {for (final r in active) r.item: r};
      if (reason == null &&
          cart?.codEmpresa == p.codEmpresa &&
          cart?.codCarrinho == p.codCarrinho &&
          savedRegistration(cart?.situacao, progress) &&
          stage != null &&
          stage.situacao == ExpeditionSituation.separado &&
          stage.codUsuarioFinalizacao == user &&
          stage.dataFinalizacao != null &&
          stage.horaFinalizacao != null &&
          stage.nomeUsuarioFinalizacao != null &&
          progress?.codEmpresa == p.codEmpresa &&
          progress?.codSepararEstoque == p.codSepararEstoque &&
          active.length == sent.length &&
          sent.every((row) {
            final current = byId[row.item];
            return current != null &&
                current.codEmpresa == p.codEmpresa &&
                current.codSepararEstoque == p.codSepararEstoque &&
                current.codCarrinho == p.codCarrinho &&
                current.codCarrinhoPercurso == p.codCarrinhoPercurso &&
                current.itemCarrinhoPercurso == p.itemCarrinhoPercurso &&
                current.codProduto == row.codProduto &&
                current.exactQuantity == row.exactQuantity &&
                current.codSeparador == row.codSeparador &&
                current.sessionId == row.sessionId &&
                current.codUnidadeMedida == row.codUnidadeMedida &&
                current.situacao ==
                    (row.situacao == ExpeditionItemSituation.quebraEstoque
                        ? ExpeditionItemSituation.quebraEstoque
                        : ExpeditionItemSituation.finalizado);
          })) {
        return Success(
          SaveSeparationCartSuccess(
            cart: stage,
            dataFinalizacao: stage.dataFinalizacao!,
            horaFinalizacao: stage.horaFinalizacao!,
            codUsuarioFinalizacao: user,
            nomeUsuarioFinalizacao: stage.nomeUsuarioFinalizacao!,
          ),
        );
      }
    } catch (error, stack) {
      AppLogger.warning(
        'Falha ao conferir o salvamento',
        tag: 'SaveSeparationCartUseCase',
        error: error,
        stackTrace: stack,
      );
    }
    return Failure(
      SaveSeparationCartFailure(
        code: reason == null ? 'SAVE_UNCONFIRMED' : failure.code,
        message: reason ?? 'Salvamento sem confirmação. Reabra o carrinho e confira o estado antes de prosseguir.',
        details: failure is CartReconciliationFailure ? null : AppFailure.forUser(failure),
      ),
    );
  }

  Future<SaveSeparationCartFailure?> _validateSeparatedQuantities(
    SaveSeparationCartParams params,
    List<SeparationItemConsultationModel> itemsSeparation,
  ) async {
    try {
      AppLogger.debug('Iniciando validação de quantidades separadas', tag: 'SaveSeparationCartUseCase');

      final separateItemsQuery = QueryBuilder()
        ..equals(SaveCartQueryFields.codEmpresa, params.codEmpresa.toString())
        ..equals(SaveCartQueryFields.codSepararEstoque, params.codSepararEstoque.toString())
        ..allRows(thenBy: ['CodProduto']);

      final separateItems = await _separateItemRepository
          .selectConsultation(separateItemsQuery)
          .timeout(const Duration(seconds: 10));

      if (separateItems.isEmpty) {
        AppLogger.debug('Nenhum item de separação encontrado para validação', tag: 'SaveSeparationCartUseCase');
        return null;
      }

      for (final item in separateItems) {
        final coverage = item.shortageCoverage;
        if (coverage != null &&
            coverage.shortage.scaledValue > BigInt.zero &&
            coverage.physical.scaledValue + coverage.shortage.scaledValue > coverage.demand.scaledValue) {
          return SaveSeparationCartFailure(
            message:
                'Separado mais falta supera o solicitado para ${item.nomeProduto}. Corrija a falta antes de salvar.',
          );
        }
      }

      final validSeparationItems = itemsSeparation
          .where(
            (item) =>
                item.situacao != ExpeditionItemSituation.cancelado &&
                item.situacao != ExpeditionItemSituation.quebraEstoque,
          )
          .toList();

      if (validSeparationItems.isEmpty) {
        AppLogger.debug('Nenhum item válido de separação encontrado para validação', tag: 'SaveSeparationCartUseCase');
        return null;
      }

      final quantidadesSeparadasPorProduto = <int, BigInt>{};

      for (final item in validSeparationItems) {
        final codProduto = item.codProduto;
        final quantidade = item.exactQuantity.scaledValue;

        quantidadesSeparadasPorProduto[codProduto] =
            (quantidadesSeparadasPorProduto[codProduto] ?? BigInt.zero) + quantidade;
      }

      AppLogger.debug('Validando ${separateItems.length} produto(s)', tag: 'SaveSeparationCartUseCase');

      for (final separateItem in separateItems) {
        final codProduto = separateItem.codProduto;
        final quantidadeSolicitada = separateItem.exactQuantity;
        final physical = quantidadesSeparadasPorProduto[codProduto] ?? BigInt.zero;

        if (physical > quantidadeSolicitada.scaledValue) {
          AppLogger.warning(
            'Quantidade separada excede solicitada para produto ${separateItem.nomeProduto} (Cod: $codProduto) - Solicitado: ${quantidadeSolicitada.wireValue}, Separado: ${StockShortageQuantity.formatScaled(physical)}',
            tag: 'SaveSeparationCartUseCase',
          );

          return SaveSeparationCartFailure.excessSeparatedQuantity(
            produtoNome: separateItem.nomeProduto,
            codProduto: codProduto,
            quantidadeSolicitada: quantidadeSolicitada.scaledValue,
            quantidadeSeparada: physical,
          );
        }
      }

      AppLogger.debug('Validação de quantidades concluída com sucesso', tag: 'SaveSeparationCartUseCase');
      return null;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao validar quantidades separadas',
        tag: 'SaveSeparationCartUseCase',
        error: e,
        stackTrace: stackTrace,
      );
      return SaveSeparationCartFailure.unexpected(e);
    }
  }

  static Future<(A, B, C)> _wait3<A, B, C>(Future<A> a, Future<B> b, Future<C> c) async {
    final r = await Future.wait([a, b, c]);
    return (r[0] as A, r[1] as B, r[2] as C);
  }

  static Future<(A, B)> _wait2<A, B>(Future<A> a, Future<B> b) async {
    final r = await Future.wait([a, b]);
    return (r[0] as A, r[1] as B);
  }
}
