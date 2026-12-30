import 'package:data7_expedicao/domain/services/shortage_deletion.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_cancellation_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';

typedef CartStage = ExpeditionCartRouteInternshipConsultationModel;

class CancelCartUseCase {
  final ShortageDeletion deletion;
  final _deletions = Expando<Map<String, dynamic>>();
  final EditPermission? beginEdit;
  final int Function()? generation;
  final BasicConsultationRepository<CartStage> stages;
  final BasicRepository<SeparationItemModel> scans;
  final BasicRepository<SeparateItemModel> lines;
  final IUserSessionService users;
  final IStockShortageRepository shortages;
  final GuardCartItems? guardItems;
  final CheckPendingCart? checkPending;
  final ICartCancellationRepository repository;
  final StockShortagePendingGuard guard;
  final bool shortageEnabled;
  final _pending = Expando<int>();
  final _allowed = Expando<bool Function()>();

  final ReadCartVersion? version;
  CancelCartUseCase({
    this.beginEdit,
    this.version,
    this.generation,
    required this.deletion,
    required this.stages,
    required this.scans,
    required this.lines,
    required this.users,
    required this.shortages,
    this.guardItems,
    this.checkPending,
    required this.repository,
    required this.guard,
    required this.shortageEnabled,
  });

  Future<UserSystemModel> _operator(CartStage stage) async {
    final user = (await users.loadUserSession())?.userSystemModel;
    if (user == null || user.codUsuario <= 0 || user.codEmpresa != stage.codEmpresa) {
      throw AuthFailure.unauthenticated();
    }
    await guard.ensureResolved(stage.codEmpresa, stage.codOrigem);
    return user;
  }

  Future<CartStage> readStage(CartStage cart) async {
    final rows = await stages.selectConsultation(
      QueryBuilder()
        ..equals('CodEmpresa', cart.codEmpresa)
        ..equals('CodCarrinhoPercurso', cart.codCarrinhoPercurso)
        ..equals('Item', cart.item),
    );
    if (rows.length != 1 ||
        rows.single.codEmpresa != cart.codEmpresa ||
        rows.single.codOrigem != cart.codOrigem ||
        rows.single.origem != ExpeditionOrigem.separacaoEstoque ||
        rows.single.item != cart.item ||
        rows.single.codCarrinho != cart.codCarrinho ||
        rows.single.codCarrinhoPercurso != cart.codCarrinhoPercurso) {
      throw const StockShortageFailure('Estágio não encontrado ou destino alterado. Atualize o carrinho.');
    }
    return rows.single;
  }

  Future<List<SeparationItemModel>> readScans(CartStage stage) => scans.select(
    QueryBuilder()
      ..equals('CodEmpresa', stage.codEmpresa)
      ..equals('CodSepararEstoque', stage.codOrigem)
      ..equals('CodCarrinhoPercurso', stage.codCarrinhoPercurso)
      ..equals('ItemCarrinhoPercurso', stage.item)
      ..allRows(thenBy: ['CodProduto']),
  );

  Future<Result<CartCancellation>> prepare(CartStage cart, {SeparationItemConsultationModel? selected}) =>
      safeCall(() async {
        if (cart.codEmpresa <= 0 ||
            cart.codOrigem <= 0 ||
            cart.codCarrinho <= 0 ||
            cart.codCarrinhoPercurso <= 0 ||
            !RegExp(r'^\d{5}$').hasMatch(cart.item) ||
            cart.origem != ExpeditionOrigem.separacaoEstoque ||
            cart.situacao != ExpeditionSituation.separando) {
          throw const StockShortageFailure('Selecione um estágio de separação aberto.');
        }
        final allowed = beginEdit?.call(cart.codEmpresa, cart.codOrigem);
        final initial = generation?.call() ?? 0;
        final user = await _operator(cart);
        await checkPending?.call(cart.codEmpresa, cart.codOrigem);
        final stage = selected != null
            ? await readStage(cart)
            : await CartStageHistory.latest<CartStage>(
                company: cart.codEmpresa,
                cart: cart.codCarrinho,
                load: stages.selectConsultation,
                matches: (row) =>
                    row.codCarrinhoPercurso == cart.codCarrinhoPercurso &&
                    row.item == cart.item &&
                    row.origem == cart.origem &&
                    row.codOrigem == cart.codOrigem &&
                    row.codUsuarioInicio == cart.codUsuarioInicio,
              );
        if (stage == null) {
          throw const StockShortageFailure(
            'Histórico divergente ou ambíguo. Confira o último uso do carrinho.',
            code: '50092',
          );
        }
        if (stage.situacao != ExpeditionSituation.separando) throw const StockShortageFailure('Estágio já encerrado.');
        final editVersion = await version?.call(editKey(stage));
        final rows = await readScans(stage);
        if (rows.any((row) => row.situacao == ExpeditionItemSituation.finalizado)) {
          throw const StockShortageFailure('Leitura FN em estágio aberto. Revise o carrinho.', code: '50092');
        }
        if (rows.any(
          (r) =>
              r.codEmpresa != stage.codEmpresa ||
              r.codSepararEstoque != stage.codOrigem ||
              r.codCarrinhoPercurso != stage.codCarrinhoPercurso ||
              r.itemCarrinhoPercurso != stage.item,
        )) {
          throw const StockShortageFailure('Itens de outro estágio. Atualize o carrinho.');
        }
        if (selected == null &&
            user.excluiCarrinhoOutroUsuario != Situation.ativo &&
            (stage.codUsuarioInicio != user.codUsuario ||
                rows.any(
                  (r) =>
                      (r.situacao == ExpeditionItemSituation.separado ||
                          r.situacao == ExpeditionItemSituation.finalizado) &&
                      r.codSeparador != user.codUsuario,
                ))) {
          throw const StockShortageFailure('Carrinho ou leitura de outro operador.');
        }
        final marks = rows
            .where(
              (r) =>
                  r.situacao == ExpeditionItemSituation.quebraEstoque && (selected == null || selected.item == r.item),
            )
            .toList();
        if (selected != null &&
            (marks.length != 1 ||
                selected.situacao != ExpeditionItemSituation.quebraEstoque ||
                selected.codEmpresa != stage.codEmpresa ||
                selected.codSepararEstoque != stage.codOrigem ||
                selected.codCarrinho != stage.codCarrinho ||
                selected.codCarrinhoPercurso != stage.codCarrinhoPercurso ||
                selected.itemCarrinhoPercurso != stage.item ||
                selected.codProduto != marks.single.codProduto ||
                selected.codUnidadeMedida != marks.single.codUnidadeMedida ||
                selected.codSeparador != marks.single.codSeparador ||
                selected.exactQuantity != marks.single.exactQuantity)) {
          throw const StockShortageFailure('A falta selecionada mudou. Confira o item novamente.');
        }
        final verified = <VerifiedShortage>[];
        Map<String, dynamic>? identity;
        if (marks.isNotEmpty) {
          if (!shortageEnabled) throw const StockShortageFailure('Cancelamento com falta desativado neste coletor.');
          if (marks.any((r) => r.codSeparador != user.codUsuario)) {
            throw const StockShortageFailure('Somente o autor pode cancelar cada falta.');
          }
          if (marks.map((r) => r.item).toSet().length != marks.length) {
            throw const StockShortageFailure('Marca de falta duplicada.');
          }
          final requested = await lines.select(
            QueryBuilder()
              ..equals('CodEmpresa', stage.codEmpresa)
              ..equals('CodSepararEstoque', stage.codOrigem)
              ..allRows(thenBy: ['CodProduto']),
          );
          for (final mark in marks) {
            final (verifiedMark, fields) = await _verify(mark, stage, requested, user);
            verified.add(verifiedMark);
            if (selected != null) identity = fields;
          }
        }
        final physical = rows.where((row) => row.situacao == ExpeditionItemSituation.separado);
        if (selected == null &&
            (rows.map((row) => row.item).toSet().length != rows.length ||
                rows.any((row) => !const {'SP', 'CA', 'QE'}.contains(row.situacao.code)) ||
                physical.any(
                  (row) =>
                      !RegExp(r'^\d{5}$').hasMatch(row.item) ||
                      row.item == '00000' ||
                      row.codProduto <= 0 ||
                      row.codSeparador <= 0 ||
                      row.codUnidadeMedida.trim().isEmpty ||
                      !row.exactQuantity.isPositive,
                ))) {
          throw const StockShortageFailure('Itens inconsistentes. Confira o carrinho antes de cancelar.');
        }
        if (editVersion != null && await version!(editKey(stage)) != editVersion) {
          throw const StockShortageFailure('Carrinho alterado durante a consulta.', code: '50092');
        }
        final request = CartCancellation(
          stage,
          user.codUsuario,
          verified,
          version: editVersion,
          individual: selected != null,
          physicalScans: physical,
        );
        _deletions[request] = identity;
        _pending[request] = initial;
        _allowed[request] = allowed;
        return request;
      });

  Future<(VerifiedShortage, Map<String, dynamic>)> _verify(
    SeparationItemModel mark,
    CartStage stage,
    List<SeparateItemModel> requested,
    UserSystemModel user,
  ) async {
    final matches = requested
        .where(
          (r) =>
              r.codEmpresa == stage.codEmpresa &&
              r.codSepararEstoque == stage.codOrigem &&
              r.codProduto == mark.codProduto &&
              r.codUnidadeMedida == mark.codUnidadeMedida,
        )
        .toList();
    if (matches.isEmpty ||
        mark.codProduto <= 0 ||
        mark.codUnidadeMedida.trim().isEmpty ||
        !RegExp(r'^\d{5}$').hasMatch(mark.item)) {
      throw const StockShortageFailure('Não foi possível identificar uma única linha solicitada para a falta.');
    }
    final requestedItem = mark.itemSolicitadoQE;
    if (requestedItem != null &&
        (!RegExp(r'^\d{5}$').hasMatch(requestedItem) ||
            requestedItem == '00000' ||
            matches.where((r) => r.item == requestedItem).length != 1)) {
      throw const StockShortageFailure('Linha vinculada à marca ausente ou ambígua.');
    }
    final contexts = <StockShortageContext>[];
    for (final candidate in matches) {
      if (requestedItem != null && candidate.item != requestedItem) continue;
      if (matches.length > 1) {
        if (candidate.shortageText == null) throw const StockShortageFailure('Falta ausente na linha solicitada.');
        if (candidate.exactShortage != mark.exactQuantity) continue;
      }
      final line = StockShortageLine(stage.codEmpresa, stage.codOrigem, candidate.item);
      final context = (await shortages.context(
        line,
        user: user.codUsuario,
        sector: user.codSetorEstoque ?? 0,
        correction: true,
      )).getOrThrow();
      if (context.line.key != line.key) throw const StockShortageFailure('Linha de falta divergente.');
      if (context.correctionFields['ItemMarca'] == mark.item) contexts.add(context);
    }
    if (contexts.length != 1) throw const StockShortageFailure('Vínculo da marca ausente ou ambíguo.');
    final context = contexts.single;
    final fields = context.correctionFields;
    final version = context.markVersion;
    if (version == null || !RegExp(r'^0x[0-9A-Fa-f]{16}$').hasMatch(version)) {
      throw const StockShortageFailure('Versão da falta ausente ou inválida. Verifique a versão do servidor.');
    }
    if (context.product != mark.codProduto ||
        context.unit != mark.codUnidadeMedida ||
        !context.shortage.isPositive ||
        context.shortage != mark.exactQuantity ||
        fields['ItemMarca'] != mark.item ||
        fields['CodCarrinho'] != stage.codCarrinho ||
        fields['CodCarrinhoPercurso'] != stage.codCarrinhoPercurso ||
        fields['ItemCarrinhoPercurso'] != stage.item) {
      throw const StockShortageFailure('A marca, o total ou o destino da falta mudou. Confira novamente.');
    }
    return (
      (row: mark, version: version, total: context.shortage),
      <String, dynamic>{
        ...context.line.fields,
        ...fields,
        'CodUsuario': user.codUsuario,
        'CodSetorEstoqueUsuario': user.codSetorEstoque ?? 0,
        'CodProduto': mark.codProduto,
        'CodUnidadeMedida': mark.codUnidadeMedida,
        'VersaoQuebra': version,
      },
    );
  }

  Future<Result<Unit>> call(CartCancellation request) => safeCall(() async {
    final initial = _pending[request];
    if (initial == null) throw const StockShortageFailure('Confirme novamente o cancelamento.');
    _pending[request] = null;
    if ((await _operator(request.stage)).codUsuario != request.operatorId ||
        _allowed[request]?.call() == false ||
        initial != (generation?.call() ?? 0)) {
      throw const StockShortageFailure('Operador ou conexão alterada. Confirme novamente.');
    }
    if (request.version != null && await version!(editKey(request.stage)) != request.version) {
      throw const StockShortageFailure('Carrinho alterado. Confira novamente.', code: '50092');
    }
    if (_allowed[request]?.call() == false || initial != (generation?.call() ?? 0)) {
      throw const StockShortageFailure('Conexão alterada. Confirme novamente.');
    }
    if (request.individual) {
      await editCartItems(guardItems, request.stage.codEmpresa, request.stage.codOrigem, () async {
        final row = _deletions[request]!;
        final session = await users.loadUserSession();
        final operator = session?.userSystemModel;
        if (session == null ||
            session.codLoginApp <= 0 ||
            operator == null ||
            operator.codEmpresa != request.stage.codEmpresa ||
            operator.codUsuario != request.operatorId ||
            (operator.codSetorEstoque ?? 0) != row['CodSetorEstoqueUsuario']) {
          throw AuthFailure.unauthenticated();
        }
        final scope = guard.scopeFor(operator.codUsuario);
        await deletion.run(
          scope,
          StockShortageLine(request.stage.codEmpresa, request.stage.codOrigem, row['Item']),
          StockShortageCommand(ShortageDeletion.event, row, loginId: session.codLoginApp),
          () => _allowed[request]?.call() != false && initial == (generation?.call() ?? 0),
          send: (beforeEmit) => repository.deleteMark(request.marks.single, beforeEmit),
        );
      });
    } else {
      await repository.cancelCart(request);
    }
    return Unit.instance;
  });
}
