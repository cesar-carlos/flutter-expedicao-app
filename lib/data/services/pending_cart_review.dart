import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';

class PendingCartReview {
  PendingCartReview(
    this.documents,
    this.stages,
    this.carts,
    this.scans,
    this.progress,
    this.audit, {
    this.reopened,
    this.version,
  });
  final ReadCartVersion? version;
  final CheckReopening? reopened;
  final DocumentFinalizationEvents documents;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicRepository<ExpeditionCartModel> carts;
  final BasicRepository<SeparationItemModel> scans;
  final BasicConsultationRepository<SeparateProgressConsultationModel> progress;
  final BasicRepository<ExpeditionCancellationModel> audit;

  Future<bool> check(Map<String, dynamic> row, {required bool confirmed}) async {
    final company = row['CodEmpresa'] as int;
    final id = row['CodSepararEstoque'] as int;
    final route = row['CodCarrinhoPercurso'] as int;
    final cart = row['CodCarrinho'] as int;
    final item = row['ItemCarrinhoPercurso'] as String;
    final cancel = row['cancel'] as bool;
    final user = row['CodUsuario'] as int;
    QueryBuilder query() => QueryBuilder()..equals('CodEmpresa', company);
    final generation = documents.generation;
    Future<List<SeparationItemModel>> readRows() => scans.select(
      query()
        ..equals('CodSepararEstoque', id)
        ..equals('CodCarrinhoPercurso', route)
        ..equals('ItemCarrinhoPercurso', item)
        ..allRows(thenBy: ['CodProduto']),
    );
    final (history, physical, rows, states, entries) = await (
      CartStageHistory.recover(
        company: company,
        cart: cart,
        load: stages.selectConsultation,
        matches: (s) =>
            s.codOrigem == id &&
            s.origem.code == 'SE' &&
            s.codCarrinhoPercurso == route &&
            s.item == item &&
            s.codUsuarioInicio == row['CodUsuarioInicio'],
      ),
      carts.select(query()..equals('CodCarrinho', cart)),
      readRows(),
      progress.selectConsultation(query()..equals('CodSepararEstoque', id)),
      cancel
          ? audit.select(
              query()
                ..equals('Origem', 'CP')
                ..equals('CodOrigem', route)
                ..equals('ItemOrigem', item),
            )
          : Future.value(<ExpeditionCancellationModel>[]),
    ).wait;
    if (generation != documents.generation || history == null) return false;
    final stage = history.original;
    final reused = !identical(stage, history.latest);
    final state = states.single;
    if (!await documents.afterCart(company, id, route, progress: state)) return false;
    if (physical.length != 1 || physical.single.codEmpresa != company || physical.single.codCarrinho != cart) {
      return false;
    }
    final registration = physical.single.situacao;
    if (reused && !await _matchesNewUse(history.latest, registration)) return false;
    if (generation != documents.generation) return false;
    final open = stage.situacao.code == 'SEPARANDO';
    if (open) {
      if (rows.any((r) => !const {'SP', 'QE', 'CA'}.contains(r.situacao.code)) ||
          physical.single.ativo != Situation.ativo ||
          state.situacao.code != 'SEPARANDO' ||
          registration != ExpeditionCartSituation.emSeparacao ||
          entries.isNotEmpty ||
          stage.dataFinalizacao != null ||
          stage.codUsuarioFinalizacao != null) {
        return false;
      }
    }
    final previous = row['VersaoEdicao'];
    final validCurrent =
        open ||
        reused ||
        (stage.situacao.code == 'SEPARADO' && savedRegistration(registration, state)) ||
        (stage.situacao.code == 'CANCELADA' && registration == ExpeditionCartSituation.liberado);
    if (!cancel &&
        previous is String &&
        validCurrent &&
        reopened != null &&
        await reopened!(editKey(stage), user, previous)) {
      // O F6 atesta a foto integral do ciclo anterior mesmo após novas edições.
      return generation == documents.generation;
    }
    if (generation != documents.generation || (open && confirmed)) return false;
    if (!open) {
      if (stage.codUsuarioFinalizacao != user ||
          stage.dataFinalizacao == null ||
          (stage.horaFinalizacao?.trim().isEmpty ?? true)) {
        return false;
      }
      if (cancel) {
        if (stage.situacao.code != 'CANCELADA' ||
            (!reused && registration != ExpeditionCartSituation.liberado) ||
            entries.length != 1) {
          return false;
        }
        final entry = entries.single;
        if (entry.codEmpresa != company ||
            entry.origem.code != 'CP' ||
            entry.codOrigem != route ||
            entry.itemOrigem != item ||
            entry.codUsuarioCancelamento != user ||
            entry.codMotivoCancelamento != 1) {
          return false;
        }
      } else if (stage.situacao.code != 'SEPARADO' || (!reused && !savedRegistration(registration, state))) {
        return false;
      }
    }
    final current = {for (final r in rows) r.item: r};
    if (current.length != rows.length ||
        rows.any(
          (r) =>
              r.codEmpresa != company ||
              r.codSepararEstoque != id ||
              r.codCarrinhoPercurso != route ||
              r.itemCarrinhoPercurso != item,
        )) {
      return false;
    }
    final originals = (row['items'] as List).cast<Map<String, dynamic>>();
    if (!cancel && originals.isEmpty) return false;
    var removed = false;
    final seen = <String>{};
    for (final snapshot in originals) {
      final original = SeparationItemModel.fromJson(snapshot);
      if ((open && original.situacao.code == 'FN') ||
          !seen.add(original.item) ||
          !RegExp(r'^\d{5}$').hasMatch(original.item) ||
          original.item == '00000' ||
          !const {'SP', 'FN', 'QE'}.contains(original.situacao.code) ||
          original.codProduto <= 0 ||
          original.codSeparador <= 0 ||
          original.codUnidadeMedida.trim().isEmpty ||
          !original.exactQuantity.isPositive) {
        return false;
      }
      final scan = current.remove(original.item);
      final shortage = original.situacao.code == 'QE';
      if (open && !shortage && scan == null) {
        if (original.sessionId.trim().isEmpty) return false;
        removed = true;
        continue;
      }
      if (!open && cancel && shortage) {
        if (scan != null) return false;
        continue;
      }
      final status = open
          ? original.situacao.code
          : cancel
          ? 'CA'
          : shortage
          ? 'QE'
          : 'FN';
      if (scan == null ||
          scan.situacao.code != status ||
          scan.codProduto != original.codProduto ||
          scan.codUnidadeMedida != original.codUnidadeMedida ||
          scan.exactQuantity != original.exactQuantity ||
          // As fotos anteriores à atualização não incluíam a sessão da leitura.
          (snapshot.containsKey('SessionId') && scan.sessionId != original.sessionId) ||
          scan.codSeparador != original.codSeparador) {
        return false;
      }
    }
    if (!removed && current.values.every((r) => r.situacao.code == 'CA')) return true;

    // Somente SP adicionadas ou removidas. Uma versão diferente e estável
    // impede o comando antigo de fechar o estágio ainda aberto.
    final read = version;
    if (!open ||
        reused ||
        confirmed ||
        read == null ||
        previous is! String ||
        !RegExp(r'^[A-F0-9]{64}$').hasMatch(previous) ||
        current.values.any((r) => r.situacao.code != 'CA' && r.situacao.code != 'SP')) {
      return false;
    }
    final key = editKey(stage);
    final before = await read(key);
    if (before == previous || !RegExp(r'^[A-F0-9]{64}$').hasMatch(before)) return false;
    final remaining = {for (final scan in rows) scan.item: scan};
    for (final scan in await readRows()) {
      final expected = remaining.remove(scan.item);
      if (expected == null ||
          expected != scan ||
          expected.codCarrinhoPercurso != scan.codCarrinhoPercurso ||
          expected.itemCarrinhoPercurso != scan.itemCarrinhoPercurso ||
          expected.situacao != scan.situacao ||
          expected.codProduto != scan.codProduto ||
          expected.codUnidadeMedida != scan.codUnidadeMedida ||
          expected.codSeparador != scan.codSeparador ||
          expected.sessionId != scan.sessionId ||
          expected.dataSeparacao != scan.dataSeparacao ||
          expected.horaSeparacao != scan.horaSeparacao ||
          expected.exactQuantity != scan.exactQuantity ||
          !RegExp(r'^\d{5}$').hasMatch(scan.item) ||
          scan.item == '00000' ||
          scan.codProduto <= 0 ||
          scan.codSeparador <= 0 ||
          scan.codUnidadeMedida.trim().isEmpty ||
          !scan.exactQuantity.isPositive ||
          (scan.situacao.code == 'SP' && scan.sessionId.trim().isEmpty)) {
        return false;
      }
    }
    return remaining.isEmpty && await read(key) == before && generation == documents.generation;
  }

  Future<bool> _matchesNewUse(
    ExpeditionCartRouteInternshipConsultationModel latest,
    ExpeditionCartSituation registration,
  ) async {
    if (latest.origem.code == 'SE' && latest.situacao.code == 'SEPARADO') {
      final rows = await progress.selectConsultation(
        QueryBuilder()
          ..equals('CodEmpresa', latest.codEmpresa)
          ..equals('CodSepararEstoque', latest.codOrigem),
      );
      if (rows.length != 1) return false;
      final state = rows.single;
      return state.codEmpresa == latest.codEmpresa &&
          state.codSepararEstoque == latest.codOrigem &&
          state.codOrigem > 0 &&
          const {'CP', 'OB'}.contains(state.origem.code) &&
          const {'SEPARANDO', 'SEPARADO', 'SEPARADO PARCIAL', 'PENDENCIA ESTOQUE'}.contains(state.situacao.code) &&
          savedRegistration(registration, state);
    }
    return switch ((latest.origem.code, latest.situacao.code)) {
      ('SE', 'SEPARANDO') => registration == ExpeditionCartSituation.emSeparacao,
      ('SE', 'CANCELADA') => registration == ExpeditionCartSituation.liberado,
      ('CO', 'CONFERINDO') => registration == ExpeditionCartSituation.emConferencia,
      ('CO', 'CONFERIDO') => registration == ExpeditionCartSituation.conferindo,
      ('CO', 'CANCELADA') => registration == ExpeditionCartSituation.separado,
      _ => false,
    };
  }
}
