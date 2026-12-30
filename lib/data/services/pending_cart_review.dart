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
    required this.recoveryVersion,
    this.reopened,
    this.version,
  });
  final ReadCartVersion recoveryVersion;
  final ReadCartVersion? version;
  final CheckReopening? reopened;
  final DocumentFinalizationEvents documents;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicRepository<ExpeditionCartModel> carts;
  final BasicRepository<SeparationItemModel> scans;
  final BasicConsultationRepository<SeparateProgressConsultationModel> progress;
  final BasicRepository<ExpeditionCancellationModel> audit;

  Future<bool> check(Map<String, dynamic> row, {required bool confirmed}) async {
    final sealed = row.containsKey('Operacao') && !confirmed;
    if (sealed && row['Aplicada'] != false) return false;
    final company = row['CodEmpresa'] as int;
    final id = row['CodSepararEstoque'] as int;
    final route = row['CodCarrinhoPercurso'] as int;
    final cart = row['CodCarrinho'] as int;
    final item = row['ItemCarrinhoPercurso'] as String;
    final key = (company: company, document: id, route: route, cart: cart, item: item);
    final initial = documents.generation;
    // A consulta também valida as ocorrências de falta, inclusive a remoção da última QE.
    final proof = row.containsKey('Operacao') ? await recoveryVersion(key) : null;
    if (proof != null && !_versionFormat.hasMatch(proof)) return false;
    if (initial != documents.generation || !await _check(row, key, confirmed, sealed)) return false;
    return (proof == null || await recoveryVersion(key) == proof) && initial == documents.generation;
  }

  Future<bool> _check(Map<String, dynamic> row, EditKey identity, bool confirmed, bool sealed) async {
    final (:company, :document, :route, :cart, :item) = identity;
    final id = document;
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
    Future<List<ExpeditionCancellationModel>> readAudit() => audit.select(
      query()
        ..equals('Origem', 'CP')
        ..equals('CodOrigem', route)
        ..equals('ItemOrigem', item)
        ..allRows(orderField: 'CodCancelamento'),
    );
    Future<
      ({
        ExpeditionCartRouteInternshipConsultationModel original,
        ExpeditionCartRouteInternshipConsultationModel latest,
      })?
    >
    readHistory() => CartStageHistory.recover(
      company: company,
      cart: cart,
      load: stages.selectConsultation,
      matches: (s) =>
          s.codOrigem == id &&
          s.origem.code == 'SE' &&
          s.codCarrinhoPercurso == route &&
          s.item == item &&
          s.codUsuarioInicio == row['CodUsuarioInicio'],
    );
    final (history, physical, rows, states, entries) = await (
      readHistory(),
      carts.select(query()..equals('CodCarrinho', cart)),
      readRows(),
      progress.selectConsultation(query()..equals('CodSepararEstoque', id)),
      readAudit(),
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
    final versioned = previous is String && _versionFormat.hasMatch(previous);
    if (row.containsKey('VersaoEdicao') && !versioned) return false;
    // O F6 comprova o salvamento anterior. O ciclo seguinte pode ter outras leituras e outro autor.
    final newCycle =
        !cancel && versioned && validCurrent && reopened != null && await reopened!(editKey(stage), user, previous);
    if (generation != documents.generation || (open && confirmed && !newCycle)) return false;
    final author = stage.codUsuarioFinalizacao;
    final remote = !open && (sealed || author != user || newCycle);
    if (remote && !newCycle && (confirmed || !versioned)) return false;
    final cancelled = stage.situacao.code == 'CANCELADA';
    if (!open) {
      if (author == null ||
          author <= 0 ||
          (!remote && cancelled != cancel) ||
          !validCurrent ||
          stage.dataFinalizacao == null ||
          (stage.horaFinalizacao?.trim().isEmpty ?? true)) {
        return false;
      }
      if (cancelled) {
        if (entries.length != 1) return false;
        final entry = entries.single;
        if (entry.dataCancelamento.year != stage.dataFinalizacao!.year ||
            entry.dataCancelamento.month != stage.dataFinalizacao!.month ||
            entry.dataCancelamento.day != stage.dataFinalizacao!.day ||
            entry.horaCancelamento.trim() != stage.horaFinalizacao!.trim()) {
          return false;
        }
        if (entry.codEmpresa != company ||
            entry.codCancelamento <= 0 ||
            entry.origem.code != 'CP' ||
            entry.codOrigem != route ||
            entry.itemOrigem != item ||
            entry.codUsuarioCancelamento != author ||
            entry.codMotivoCancelamento != 1) {
          return false;
        }
      } else if (stage.situacao.code != 'SEPARADO' || entries.isNotEmpty) {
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
    if (sealed && !_validShortageLinks(rows)) return false;
    final originals = (row['items'] as List).cast<Map<String, dynamic>>();
    if (!cancel && originals.isEmpty) return false;
    var snapshotChanged = false;
    final seen = <String>{};
    for (final snapshot in originals) {
      final original = SeparationItemModel.fromJson(snapshot);
      if (((open || remote) && original.situacao.code == 'FN') ||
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
      if (newCycle) continue;
      final scan = current.remove(original.item);
      final shortage = original.situacao.code == 'QE';
      if ((open || remote) && original.situacao.code == 'SP' && scan == null) {
        if (original.sessionId.trim().isEmpty) return false;
        snapshotChanged = true;
        continue;
      }
      if (sealed && shortage && !cancelled) {
        if (scan == null) {
          snapshotChanged = true;
          continue;
        }
        if (scan.situacao.code != 'QE' ||
            scan.codProduto != original.codProduto ||
            scan.codUnidadeMedida != original.codUnidadeMedida) {
          return false;
        }
        if (scan.exactQuantity != original.exactQuantity ||
            scan.codSeparador != original.codSeparador ||
            scan.sessionId != original.sessionId) {
          snapshotChanged = true;
        }
        continue;
      }
      if (cancelled && shortage) {
        if (scan != null) return false;
        continue;
      }
      final status = open
          ? original.situacao.code
          : cancelled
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
    final unchanged = !snapshotChanged && current.values.every((r) => r.situacao.code == 'CA');
    if (!open && (remote || row.containsKey('Operacao'))) {
      if (!remote && !unchanged) return false;
      // O encerramento de outra sessão torna o comando local inaplicável.
      // Nunca atribuir esse encerramento ao operador da pendência.
      if (remote && rows.any((r) => r.situacao.code == 'FN' && r.sessionId.trim().isEmpty)) return false;
      if (cancelled
          ? rows.any((r) => r.situacao.code != 'CA')
          : (!rows.any((r) => r.situacao.code == 'FN' || r.situacao.code == 'QE') ||
                rows.any((r) => !const {'CA', 'FN', 'QE'}.contains(r.situacao.code)) ||
                (!sealed && !newCycle && current.values.any((r) => r.situacao.code == 'QE')))) {
        return false;
      }
      if (!_sameRows(rows, await readRows())) return false;
      final auditAgain = await readAudit();
      if (auditAgain.length != entries.length) return false;
      if (cancelled) {
        final a = entries.single;
        final b = auditAgain.single;
        if (a.codEmpresa != b.codEmpresa ||
            a.codCancelamento != b.codCancelamento ||
            a.origem != b.origem ||
            a.codOrigem != b.codOrigem ||
            a.itemOrigem != b.itemOrigem ||
            a.codMotivoCancelamento != b.codMotivoCancelamento ||
            a.codUsuarioCancelamento != b.codUsuarioCancelamento ||
            a.dataCancelamento != b.dataCancelamento ||
            a.horaCancelamento != b.horaCancelamento) {
          return false;
        }
      }
      final registrations = await carts.select(query()..equals('CodCarrinho', cart));
      if (registrations.length != 1 ||
          registrations.single.codEmpresa != company ||
          registrations.single.codCarrinho != cart ||
          registrations.single.situacao != registration ||
          registrations.single.ativo != physical.single.ativo) {
        return false;
      }
      final latest = await readHistory();
      return generation == documents.generation &&
          latest != null &&
          _sameStage(stage, latest.original) &&
          _sameStage(history.latest, latest.latest);
    }
    if (!open) return unchanged;
    // Fotos legadas sem versão não permitem inferir inclusões ou remoções.
    if (!row.containsKey('VersaoEdicao')) return unchanged;
    final read = version;
    if (reused ||
        (confirmed && !newCycle) ||
        read == null ||
        !versioned ||
        (!sealed && !newCycle && current.values.any((r) => r.situacao.code != 'CA' && r.situacao.code != 'SP'))) {
      return false;
    }
    final key = editKey(stage);
    final before = await read(key);
    if (!_versionFormat.hasMatch(before) || ((newCycle || !unchanged) && before == previous)) return false;
    if (!_sameRows(rows, await readRows())) return false;
    if (newCycle) {
      final latest = await readHistory();
      if (latest == null || !_sameStage(stage, latest.original) || !_sameStage(stage, latest.latest)) return false;
    }
    return await read(key) == before && generation == documents.generation;
  }

  // A versão de recuperação prova o espelho de cada ocorrência no servidor.
  // Quando há mais de uma marca do produto, exija linhas distintas e estáveis.
  bool _validShortageLinks(List<SeparationItemModel> rows) {
    final linked = <String>{};
    final products = <(int, String), bool>{};
    for (final mark in rows.where((r) => r.situacao.code == 'QE')) {
      final line = mark.itemSolicitadoQE;
      final key = (mark.codProduto, mark.codUnidadeMedida);
      if (line != null && (!RegExp(r'^\d{5}$').hasMatch(line) || line == '00000' || !linked.add(line))) return false;
      if (products.containsKey(key) && (products[key] != true || line == null)) return false;
      products[key] = line != null;
    }
    return true;
  }

  static final _versionFormat = RegExp(r'^[A-F0-9]{64}$');

  bool _sameStage(ExpeditionCartRouteInternshipConsultationModel a, ExpeditionCartRouteInternshipConsultationModel b) =>
      editKey(a) == editKey(b) &&
      a.origem == b.origem &&
      a.vinculoCOValido == b.vinculoCOValido &&
      a.carrinhoAgrupador == b.carrinhoAgrupador &&
      a.codCarrinhoAgrupador == b.codCarrinhoAgrupador &&
      a.ativo == b.ativo &&
      a.situacao == b.situacao &&
      a.dataInicio == b.dataInicio &&
      a.horaInicio == b.horaInicio &&
      a.codUsuarioInicio == b.codUsuarioInicio &&
      a.dataFinalizacao == b.dataFinalizacao &&
      a.horaFinalizacao == b.horaFinalizacao &&
      a.codUsuarioFinalizacao == b.codUsuarioFinalizacao;

  bool _sameRows(List<SeparationItemModel> rows, List<SeparationItemModel> fresh) {
    final remaining = {for (final scan in rows) scan.item: scan};
    for (final scan in fresh) {
      final expected = remaining.remove(scan.item);
      if (expected == null ||
          expected != scan ||
          expected.codCarrinhoPercurso != scan.codCarrinhoPercurso ||
          expected.itemCarrinhoPercurso != scan.itemCarrinhoPercurso ||
          expected.situacao != scan.situacao ||
          expected.itemSolicitadoQE != scan.itemSolicitadoQE ||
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
    return remaining.isEmpty;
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
      ('CO', 'CONFERIDO') =>
        registration == ExpeditionCartSituation.conferindo &&
            latest.ativo == Situation.ativo &&
            latest.vinculoCOValido &&
            latest.codCarrinhoAgrupador == null,
      ('CO', 'AGRUPADO') =>
        registration == ExpeditionCartSituation.liberado &&
            latest.ativo == Situation.ativo &&
            latest.vinculoCOValido &&
            latest.carrinhoAgrupador == Situation.inativo &&
            (latest.codCarrinhoAgrupador ?? 0) > 0 &&
            latest.codCarrinhoAgrupador != latest.codCarrinho,
      ('CO', 'CANCELADA') => registration == ExpeditionCartSituation.separado,
      _ => false,
    };
  }
}
