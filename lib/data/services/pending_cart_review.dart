import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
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
    this.originalStages,
    this.reopened,
    this.version,
  });
  final BasicRepository<ExpeditionCartRouteInternshipModel>? originalStages;
  final ReadCartVersion recoveryVersion;
  final ReadCartVersion? version;
  final CheckReopening? reopened;
  final DocumentFinalizationEvents documents;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicRepository<ExpeditionCartModel> carts;
  final BasicRepository<SeparationItemModel> scans;
  final BasicConsultationRepository<SeparateProgressConsultationModel> progress;
  final BasicRepository<ExpeditionCancellationModel> audit;

  EditKey _key(Map<String, dynamic> row) => (
    company: row['CodEmpresa'] as int,
    document: row['CodSepararEstoque'] as int,
    route: row['CodCarrinhoPercurso'] as int,
    cart: row['CodCarrinho'] as int,
    item: row['ItemCarrinhoPercurso'] as String,
  );

  Future<bool> check(Map<String, dynamic> row, {required bool confirmed}) async {
    final hasOperation = row.containsKey('Operacao');
    final sealed = hasOperation && !confirmed;
    if (hasOperation) {
      final version = row['VersaoEdicao'];
      if (version is! String || !_versionFormat.hasMatch(version)) return false;
      if ((sealed || row.containsKey('Aplicada')) && row['Aplicada'] != confirmed) return false;
    }
    final key = _key(row);
    final initial = documents.generation;
    bool current() => initial == documents.generation && !documents.active.cancelled(key.company, key.document);
    if (!current()) return false;
    // A consulta também valida as ocorrências de falta, inclusive a remoção da última QE.
    final proof = hasOperation ? await recoveryVersion(key) : null;
    if (proof != null && !_versionFormat.hasMatch(proof)) return false;
    if (!current() || !await _check(row, key, confirmed, sealed) || !current()) return false;
    return (proof == null || await recoveryVersion(key) == proof) && current();
  }

  Future<bool> _check(Map<String, dynamic> row, EditKey identity, bool confirmed, bool sealed) async {
    final (:company, :document, :route, :cart, :item) = identity;
    final id = document;
    final cancel = row['cancel'] as bool;
    final user = row['CodUsuario'] as int;
    QueryBuilder query() => QueryBuilder()..equals('CodEmpresa', company);
    final generation = documents.generation;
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
      _readRows(identity),
      progress.selectConsultation(query()..equals('CodSepararEstoque', id)),
      _readAudit(identity),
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
    if (reused && !await _matchesNewUse(history.latest, physical.single)) return false;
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
        if (!_matchesAudit(entries, identity, author, stage.dataFinalizacao, stage.horaFinalizacao)) return false;
      } else if (stage.situacao.code != 'SEPARADO' || entries.isNotEmpty) {
        return false;
      }
    }
    final snapshot = _compareSnapshot(
      row,
      identity,
      rows,
      open: open,
      remote: remote,
      sealed: sealed,
      cancelled: cancelled,
      newCycle: newCycle,
    );
    if (snapshot == null) return false;
    final (:unchanged, :current) = snapshot;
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
      if (!_sameRows(rows, await _readRows(identity))) return false;
      final auditAgain = await _readAudit(identity);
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
    if (!_sameRows(rows, await _readRows(identity))) return false;
    if (newCycle) {
      final latest = await readHistory();
      if (latest == null || !_sameStage(stage, latest.original) || !_sameStage(stage, latest.latest)) return false;
    }
    return await read(key) == before && generation == documents.generation;
  }

  Future<List<SeparationItemModel>> _readRows(EditKey key) => scans.select(
    QueryBuilder()
      ..equals('CodEmpresa', key.company)
      ..equals('CodSepararEstoque', key.document)
      ..equals('CodCarrinhoPercurso', key.route)
      ..equals('ItemCarrinhoPercurso', key.item)
      ..allRows(thenBy: ['CodProduto']),
  );

  Future<List<ExpeditionCancellationModel>> _readAudit(EditKey key) => audit.select(
    QueryBuilder()
      ..equals('CodEmpresa', key.company)
      ..equals('Origem', 'CP')
      ..equals('CodOrigem', key.route)
      ..equals('ItemOrigem', key.item)
      ..allRows(orderField: 'CodCancelamento'),
  );

  bool _matchesAudit(List<ExpeditionCancellationModel> entries, EditKey key, int author, DateTime? date, String? time) {
    if (entries.length != 1 ||
        date == null ||
        date.year <= 1970 ||
        time == null ||
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$').hasMatch(time.trim())) {
      return false;
    }
    final entry = entries.single;
    return entry.codEmpresa == key.company &&
        entry.codCancelamento > 0 &&
        entry.origem.code == 'CP' &&
        entry.codOrigem == key.route &&
        entry.itemOrigem == key.item &&
        entry.codUsuarioCancelamento == author &&
        entry.codMotivoCancelamento == 1 &&
        entry.dataCancelamento.year == date.year &&
        entry.dataCancelamento.month == date.month &&
        entry.dataCancelamento.day == date.day &&
        entry.horaCancelamento.trim() == time.trim();
  }

  /// O ERP preserva usos cancelados antes do documento, inclusive no mesmo segundo.
  Future<ExpeditionCartRouteInternshipModel?> _cancelledStage(EditKey key) async {
    final initial = documents.generation;
    final repository = originalStages;
    if (repository == null) return null;
    final entry = await documents.erpCancellation(key.company, key.document, key.route);
    if (initial != documents.generation || entry == null) return null;
    final found = await repository.select(
      QueryBuilder()
        ..equals('CodEmpresa', key.company)
        ..equals('CodCarrinhoPercurso', key.route)
        ..equals('Item', key.item),
    );
    if (initial != documents.generation ||
        !documents.acceptsEvents ||
        !documents.acceptsCompany(key.company) ||
        !documents.active.cancelled(key.company, key.document) ||
        found.length != 1) {
      return null;
    }
    final stage = found.single;
    final start = CartStageHistory.timestamp(stage.dataInicio, stage.horaInicio);
    final end = CartStageHistory.timestamp(stage.dataFinalizacao, stage.horaFinalizacao);
    final terminal = CartStageHistory.timestamp(entry.dataCancelamento, entry.horaCancelamento);
    if (stage.origem.code != 'SE' ||
        editKey(stage) != key ||
        stage.situacao.code != 'CANCELADA' ||
        stage.codUsuarioInicio <= 0 ||
        (stage.codUsuarioFinalizacao ?? 0) <= 0 ||
        start == null ||
        end == null ||
        terminal == null ||
        end.isBefore(start) ||
        end.isAfter(terminal)) {
      return null;
    }
    return stage;
  }

  Future<bool> cancelledItemStage(EditKey key) async {
    if (await _cancelledStage(key) != null) return true;
    if (documents.active.cancelled(key.company, key.document)) {
      throw StateError('Cancelamento sem comprovação integral.');
    }
    return false;
  }

  /// O ERP pode preservar leituras históricas e o carrinho já pode ter outro uso.
  /// O arquivamento comprova o uso original sem depender do cadastro atual.
  Future<bool> cancelledByErp(Map<String, dynamic> row, {required bool confirmed}) async {
    if (!row.containsKey('Operacao') || ((!confirmed || row.containsKey('Aplicada')) && row['Aplicada'] != confirmed)) {
      return false;
    }
    final initial = documents.generation;
    final key = _key(row);
    final user = row['CodUsuario'] as int;
    final cancel = row['cancel'] as bool;
    final version = row['VersaoEdicao'];
    bool current() =>
        initial == documents.generation &&
        documents.acceptsEvents &&
        documents.acceptsCompany(key.company) &&
        documents.active.cancelled(key.company, key.document);
    if (version is! String || !_versionFormat.hasMatch(version)) return false;
    final stage = await _cancelledStage(key);
    if (!current() || stage == null || stage.codUsuarioInicio != row['CodUsuarioInicio']) return false;
    if (!confirmed) return true;
    if (!cancel) {
      final proof = reopened;
      return proof != null && await proof(key, user, version) && current();
    }
    if (stage.codUsuarioFinalizacao != user) return false;
    final entries = await _readAudit(key);
    if (!current() || !_matchesAudit(entries, key, user, stage.dataFinalizacao, stage.horaFinalizacao)) return false;
    final rows = await _readRows(key);
    if (!current() || rows.any((scan) => scan.situacao.code != 'CA')) return false;
    final snapshot = _compareSnapshot(
      row,
      key,
      rows,
      open: false,
      remote: false,
      sealed: false,
      cancelled: true,
      newCycle: false,
    );
    return snapshot != null && snapshot.unchanged && _sameRows(rows, await _readRows(key)) && current();
  }

  ({bool unchanged, Map<String, SeparationItemModel> current})? _compareSnapshot(
    Map<String, dynamic> row,
    EditKey identity,
    List<SeparationItemModel> rows, {
    required bool open,
    required bool remote,
    required bool sealed,
    required bool cancelled,
    required bool newCycle,
  }) {
    final (:company, document: id, :route, :item, cart: _) = identity;
    final cancel = row['cancel'] as bool;
    final current = {for (final r in rows) r.item: r};
    if (current.length != rows.length ||
        rows.any(
          (r) =>
              r.codEmpresa != company ||
              r.codSepararEstoque != id ||
              r.codCarrinhoPercurso != route ||
              r.itemCarrinhoPercurso != item,
        )) {
      return null;
    }
    if (row.containsKey('Operacao') && !_validShortageLinks(rows)) return null;
    final originals = (row['items'] as List).cast<Map<String, dynamic>>();
    if (!cancel && originals.isEmpty) return null;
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
        return null;
      }
      if (newCycle) continue;
      final scan = current.remove(original.item);
      final shortage = original.situacao.code == 'QE';
      if ((open || remote) && original.situacao.code == 'SP' && scan == null) {
        if (original.sessionId.trim().isEmpty) return null;
        snapshotChanged = true;
        continue;
      }
      if (sealed && shortage && !cancelled) {
        if (scan == null) {
          snapshotChanged = true;
          continue;
        }
        if (scan.situacao.code != 'QE' ||
            scan.codSeparador != original.codSeparador ||
            scan.codProduto != original.codProduto ||
            scan.codUnidadeMedida != original.codUnidadeMedida) {
          return null;
        }
        if (scan.exactQuantity != original.exactQuantity || scan.sessionId != original.sessionId) {
          snapshotChanged = true;
        }
        continue;
      }
      if (cancelled && shortage) {
        if (scan != null) return null;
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
        return null;
      }
    }
    final unchanged = !snapshotChanged && current.values.every((r) => r.situacao.code == 'CA');
    return (unchanged: unchanged, current: current);
  }

  // A versão de recuperação prova o espelho de cada ocorrência no servidor.
  // Cada marca precisa identificar uma única linha, mesmo sem outra QE no carrinho.
  bool _validShortageLinks(List<SeparationItemModel> rows) {
    final linked = <String>{};
    for (final mark in rows.where((r) => r.situacao.code == 'QE')) {
      final line = mark.itemSolicitadoQE;
      if (line == null || !RegExp(r'^\d{5}$').hasMatch(line) || line == '00000' || !linked.add(line)) return false;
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
          !expected.sameReadingAs(scan) ||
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
    ExpeditionCartModel physical,
  ) async {
    final registration = physical.situacao;
    if (latest.origem.code == 'CO' &&
        const {'CONFERIDO', 'AGRUPADO'}.contains(latest.situacao.code) &&
        (physical.ativo != Situation.ativo || latest.ativo != Situation.ativo || !latest.vinculoCOValido)) {
      return false;
    }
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
      ('CO', 'CONFERIDO') => registration == ExpeditionCartSituation.conferindo && latest.codCarrinhoAgrupador == null,
      ('CO', 'AGRUPADO') =>
        registration == ExpeditionCartSituation.liberado &&
            latest.carrinhoAgrupador == Situation.inativo &&
            (latest.codCarrinhoAgrupador ?? 0) > 0 &&
            latest.codCarrinhoAgrupador != latest.codCarrinho,
      ('CO', 'CANCELADA') => registration == ExpeditionCartSituation.separado,
      _ => false,
    };
  }
}
