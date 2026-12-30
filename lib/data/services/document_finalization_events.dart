import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'dart:async';
import 'package:data7_expedicao/domain/models/separation_finalization.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_check_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';

typedef _Key = ({int company, int? check, String? operation, int separation, int route});
typedef _Notice = ({String? session, String operation, SeparationFinalization? receipt});
typedef DocumentRefresh = void Function(SeparateConsultationModel document, int route, String? session);

/// O F12 não altera os estágios nem transforma a separação em CONFERIDO.
class DocumentFinalizationEvents {
  DocumentFinalizationEvents(
    this.events,
    this.socket,
    this.checks,
    this.routes,
    this.documents,
    this.separations, {
    this.cancellationAudit,
    this.cancellationHeaders,
    this.recoverPending,
    this.recoverCancelled,
    this.server,
    ActiveSeparations? active,
    ReadCancellationLock? readCancellation,
  }) : active = active ?? ActiveSeparations() {
    if (readCancellation != null) {
      this.active.enableLock(
        readCancellation,
        (company, id) {
          if (acceptsCompany(company)) unawaited(_reviewCancelled(company, id));
        },
        (error, stack) => AppLogger.warning(
          'Falha ao consultar bloqueio de cancelamento',
          tag: 'DocumentFinalizationEvents',
          error: error,
          stackTrace: stack,
        ),
      );
    }
  }
  final BasicRepository<ExpeditionCancellationModel>? cancellationAudit;
  final BasicRepository<SeparateModel>? cancellationHeaders;
  final ActiveSeparations active;
  final Future<void> Function()? recoverPending;
  final Future<bool> Function(int, int)? recoverCancelled;
  final ISeparationFinalizationRepository separations;

  final EventService events;
  final ISocketConnectionPort socket;
  final BasicConsultationRepository<ExpeditionCheckConsultationModel> checks;
  final BasicRepository<ExpeditionCartRouteModel> routes;
  final BasicConsultationRepository<SeparateConsultationModel> documents;
  static const _id = 'exp-conference-finalization';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  final _known = <_Key, _Notice>{};
  final _reading = <_Key, int>{};
  int _sequence = 0;
  final _published = <(int, String)>{};
  final _seen = <(int, bool, String)>{};
  DocumentRefresh? _publish;
  String? _user;
  int _generation = 0;
  bool _connected = false;
  int get generation => _generation;
  bool get acceptsEvents => _connected;
  int _identity = 0;
  int get identity => _identity;
  final String? Function()? server;
  bool _background = false;
  int? _operator;
  int? _company;
  int? _login;
  int _sector = 0;
  bool acceptsCompany(int company) => _company == null || _company == company;

  // O ciclo da sessão continua mesmo sem telas inscritas nos eventos.
  void setOperator(int? operator, {int? company, int? login, int? sector}) {
    final access = active.access;
    if (access != null) access.onChanged = _connectionChanged;
    _sector = sector ?? 0;
    _company = company;
    _login = login;
    if (!_background && _publish == null) socket.addListener(_connectionChanged);
    _background = true;
    _operator = operator != null && operator > 0 ? operator : null;
    _connectionChanged();
  }

  void start(DocumentRefresh publish) {
    if (_publish != null) return;
    _publish = publish;
    events.subscribe(
      'conferencia.finalizar.listen',
      EventListenerModel(id: _id, event: Event.update, callback: _receive),
    );
    events.subscribe(
      'separacao.finalizar.listen',
      EventListenerModel(
        id: '$_id-se',
        allEvent: true,
        event: Event.update,
        callback: (event) => _receive(event, separationEvent: true),
      ),
    );
    if (!_background) socket.addListener(_connectionChanged);
    _connectionChanged();
  }

  void stop() {
    if (!_background) socket.removeListener(_connectionChanged);
    events.unsubscribe(_id);
    events.unsubscribe('$_id-se');
    _publish = null;
    if (_background) return;
    events.unsubscribe('$_id-erp');
    if (active.lock != null) events.unsubscribe('$_id-lock');
    active.lock?.connection(false);
    _monitoring = false;
    _connected = false;
    _pending.clear();
    _generation++;
  }

  bool _monitoring = false;
  void _monitorCancellation() {
    if (_monitoring) return;
    events.subscribe(
      'separar.update.listen',
      EventListenerModel(
        id: '$_id-erp',
        allEvent: true,
        event: Event.update,
        callback: (event) {
          if (!_connected) return;
          final rows = event.data?['Data'];
          if (rows is! List) return;
          for (final row in rows) {
            if (row is! Map || row['Situacao'] != 'CANCELADA') continue;
            try {
              final document = SeparateConsultationModel.fromJson(Map<String, dynamic>.from(row));
              active.accept(document);
              final company = document.codEmpresa;
              final id = document.codSepararEstoque;
              if (active.cancelled(company, id) && acceptsCompany(company)) {
                unawaited(_reviewCancelled(company, id));
              }
            } catch (error, stack) {
              AppLogger.warning(
                'Cancelamento inválido na consulta de separação',
                tag: 'DocumentFinalizationEvents',
                error: error,
                stackTrace: stack,
              );
            }
          }
        },
      ),
    );
    if (active.lock != null) {
      events.subscribe(
        'separacao.cancelamento.listen',
        EventListenerModel(
          id: '$_id-lock',
          event: Event.update,
          allEvent: true,
          callback: (event) {
            if (!_connected) return;
            final data = event.data?['Data'];
            if (data is! List || data.length != 1 || data.single is! Map) return;
            final row = data.single as Map;
            try {
              final status = CancellationStatus.parse(row);
              if (status.status == 'CANCELADA' && active.cancelled(status.company, status.document)) {
                if (acceptsCompany(status.company)) unawaited(_reviewCancelled(status.company, status.document));
                return;
              }
              active.lock!.receive(status);
            } catch (error, stack) {
              AppLogger.warning(
                'Aviso de bloqueio inválido',
                tag: 'DocumentFinalizationEvents',
                error: error,
                stackTrace: stack,
              );
              final company = row['CodEmpresa'];
              final id = row['CodSepararEstoque'];
              if (company is int && company > 0 && id is int && id > 0) unawaited(active.lock!.refresh(company, id));
            }
          },
        ),
      );
    }
    _monitoring = true;
  }

  final _reviews = <(int, int, int)>{};
  final _reviewing = <(int, int, int), bool>{};

  Future<void> _reviewCancelled(int company, int id) async {
    final recover = recoverCancelled;
    final key = (_generation, company, id);
    if (recover == null || _reviews.contains(key)) return;
    if (_reviewing.containsKey(key)) {
      _reviewing[key] = true;
      return;
    }
    try {
      do {
        _reviewing[key] = false;
        try {
          if (await recover(company, id)) {
            if (key.$1 == _generation) _reviews.add(key);
            return;
          }
        } catch (error, stack) {
          AppLogger.warning(
            'Pendência preservada após cancelamento pelo ERP',
            tag: 'DocumentFinalizationEvents',
            error: error,
            stackTrace: stack,
          );
        }
      } while (key.$1 == _generation && _reviewing[key] == true);
    } finally {
      _reviewing.remove(key);
    }
  }

  /// O aviso isolado não comprova o desfecho de uma tentativa por UUID.
  Future<ExpeditionCancellationModel?> erpCancellation(int company, int id, int route) async {
    final initial = _generation;
    if (company <= 0 || id <= 0 || route <= 0 || !_connected || !acceptsCompany(company)) return null;
    final document = (await documents.selectConsultation(
      QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodSepararEstoque', id),
    )).single;
    if (initial != _generation ||
        document.codEmpresa != company ||
        document.codSepararEstoque != id ||
        document.situacao.code != 'CANCELADA') {
      return null;
    }
    active.accept(document);
    final headers = await cancellationHeaders?.select(
      QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodSepararEstoque', id),
    );
    if (headers == null || headers.length != 1 || initial != _generation) return null;
    final header = headers.single;
    final date = header.dataCancelamento;
    if (header.codEmpresa != company ||
        header.codSepararEstoque != id ||
        header.situacao.code != 'CANCELADA' ||
        date == null) {
      return null;
    }
    final path = (await routes.select(
      QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodCarrinhoPercurso', route),
    )).single;
    final audit = await cancellationAudit?.select(
      QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('Origem', 'SE')
        ..equals('CodOrigem', id)
        ..allRows(orderField: 'CodCancelamento'),
    );
    if (audit == null || audit.length != 1) return null;
    final entry = audit.single;
    final valid =
        initial == _generation &&
        _connected &&
        acceptsCompany(company) &&
        entry.codEmpresa == company &&
        entry.origem.code == 'SE' &&
        entry.codOrigem == id &&
        entry.itemOrigem.trim().isEmpty &&
        entry.codCancelamento > 0 &&
        entry.codUsuarioCancelamento > 0 &&
        entry.codUsuarioCancelamento == header.codUsuarioCancelamento &&
        (entry.codMotivoCancelamento ?? 0) > 0 &&
        entry.codMotivoCancelamento == header.codMotivoCancelamento &&
        entry.dataCancelamento.year > 1970 &&
        entry.dataCancelamento.year == date.year &&
        entry.dataCancelamento.month == date.month &&
        entry.dataCancelamento.day == date.day &&
        entry.horaCancelamento.trim() == header.horaCancelamento?.trim() &&
        RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$').hasMatch(entry.horaCancelamento.trim()) &&
        path.codEmpresa == company &&
        path.codCarrinhoPercurso == route &&
        path.origem.code == 'SE' &&
        path.codOrigem == id &&
        path.situacao == ExpeditionCartSituation.cancelada;
    return valid ? entry : null;
  }

  Future<void> _checkDocument(int company, int id, int generation) async {
    final fresh = (await documents.selectConsultation(
      QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodSepararEstoque', id),
    )).single;
    if (generation != _generation) return;
    if (fresh.codEmpresa != company || fresh.codSepararEstoque != id || fresh.situacao.code == 'NÃO LOCALIZADO') {
      throw StateError('Documento divergente na reconexão.');
    }
    active.accept(fresh);
    active.lock?.checkDocument(company, id, fresh.situacao.code);
    active.verified(company, id);
  }

  void _connectionChanged() {
    final context = _background ? '${server?.call()}|$_company|$_login|$_operator|$_sector' : socket.userId;
    final access = active.access;
    final company = _company;
    if (!socket.isConnected &&
        _connected &&
        _background &&
        company != null &&
        access != null &&
        access.permits(company)) {
      // A notificação do socket pode anteceder o listener da autenticação.
      access.suspend();
      return;
    }
    final confirmed =
        access == null || (company != null && access.matches(company, _operator, login: _login, sector: _sector));
    final connected = socket.isConnected && (!_background || (_operator != null && confirmed));
    final changed = _user != context;
    if (changed) {
      if (_user != null) active.clear();
      _identity++;
      _user = context;
      _pending.clear();
      _known.clear();
      _published.clear();
      _seen.clear();
      _generation++;
    }
    if (!changed && _connected == connected) return;
    _pending.clear();
    _connected = connected;
    _reviews.clear();
    active.lock?.connection(connected);
    _published.clear();
    _generation++;
    if (!_connected) {
      active.suspendEditors();
      return;
    }
    active.revalidate = (company, id) async {
      if (!_connected) throw StateError('Servidor desconectado.');
      final initial = _generation;
      final lock = active.lock;
      await Future.wait<void>([
        if (active.recovery != null) active.recovery!.refresh((company, id)).then<void>((_) {}),
        if (lock != null) lock.refresh(company, id).then<void>((_) {}),
        if (lock == null || active.needsDocument(company, id)) _checkDocument(company, id, initial),
      ]);
    };
    _monitorCancellation();
    unawaited(_recover(_generation));
  }

  Future<void> _recover(int generation) async {
    // O ERP pode ter cancelado também o único percurso durante a queda.
    active.suspendEditors();
    final editors = active.editing;
    for (final key in editors) {
      unawaited(active.recovery?.refresh(key));
    }
    final lock = active.lock;
    if (lock != null) {
      for (final (company, id) in {...editors, ...lock.pending}) {
        unawaited(lock.refresh(company, id));
      }
    }
    for (final (company, id) in editors) {
      if (generation != _generation) return;
      try {
        await _checkDocument(company, id, generation);
      } catch (error, stack) {
        if (generation == _generation) active.failVerification(company, id);
        AppLogger.warning(
          'Falha ao revalidar documento em edição',
          tag: 'DocumentFinalizationEvents',
          error: error,
          stackTrace: stack,
        );
      }
    }
    if (generation != _generation) return;
    final recent = _known.entries.toList().reversed;
    try {
      if (recoverPending != null) await recoverPending!();
    } catch (error, stack) {
      AppLogger.warning(
        'Falha ao recuperar pendências de carrinho',
        tag: 'DocumentFinalizationEvents',
        error: error,
        stackTrace: stack,
      );
    }
    if (generation != _generation) return;
    final refreshed = <_Key>{};
    for (final document in active.snapshot()) {
      if (generation != _generation) return;
      final company = document.codEmpresa;
      final id = document.codSepararEstoque;
      try {
        if (active.cancelled(company, id)) continue;
        final paths = (await routes.select(
          QueryBuilder()
            ..equals('CodEmpresa', company)
            ..equals('Origem', 'SE')
            ..equals('CodOrigem', id)
            ..allRows(orderField: 'CodCarrinhoPercurso'),
        )).where((path) => path.situacao != ExpeditionCartSituation.cancelada);
        if (generation != _generation) return;
        if (paths.length != 1 && !editors.contains((company, id))) {
          await _checkDocument(company, id, generation);
          if (generation != _generation) return;
          if (active.cancelled(company, id)) continue;
        }
        if (paths.isEmpty) continue;
        final route = paths.single;
        if (generation != _generation) return;
        if (route.codEmpresa != company ||
            route.origem.code != 'SE' ||
            route.codOrigem != id ||
            route.codCarrinhoPercurso <= 0) {
          throw StateError('Percurso divergente na reconexão.');
        }
        final key = (company: company, check: null, operation: null, separation: id, route: route.codCarrinhoPercurso);
        refreshed.add(key);
        if (_pending.containsKey(key)) continue;
        if (SeparationFinalization.statuses.contains(document.situacao.code) &&
            (!_known.containsKey(key) || _known[key]?.operation == 'history')) {
          const history = (session: null, operation: 'history', receipt: null);
          _known[key] = history;
          await _read(key, history, recovery: true);
        } else {
          await afterCart(company, id, route.codCarrinhoPercurso);
        }
      } catch (error, stack) {
        AppLogger.warning(
          'Falha ao recuperar separação ativa',
          tag: 'DocumentFinalizationEvents',
          error: error,
          stackTrace: stack,
        );
      }
    }
    // Revalida primeiro os documentos mais recentes sem disparar uma rajada de consultas.
    for (final entry in recent) {
      if (generation != _generation) return;
      if (refreshed.contains(entry.key) || _pending.containsKey(entry.key) || _known[entry.key] != entry.value) {
        continue;
      }
      await _read(entry.key, entry.value, recovery: true);
    }
  }

  final _pending = <_Key, Completer<SeparateConsultationModel?>>{};

  // A resposta do carrinho não identifica o autor nem a operação do fechamento do documento.
  Future<bool> afterCart(int company, int document, int route, {SeparateProgressConsultationModel? progress}) async {
    if (!_background && _publish == null && _user != socket.userId) {
      _pending.clear();
      _known.clear();
      _seen.clear();
      _user = socket.userId;
    }
    final key = (company: company, check: null, operation: null, separation: document, route: route);
    const notice = (session: null, operation: '', receipt: null);
    _known.remove(key);
    _known[key] = notice;
    if (!_connected) {
      _trim();
      return false;
    }
    // Resposta local e eco podem se sobrepor. Ambos aguardam a leitura mais recente.
    final previous = _pending[key];
    final pending = _pending[key] = Completer<SeparateConsultationModel?>();
    previous?.complete(pending.future);
    final valid = await _read(key, notice, recovery: false);
    if (_pending[key] == pending) _pending.remove(key);
    if (!pending.isCompleted) pending.complete(valid);
    final current = await pending.future;
    if (current == null || !_connected) return false;
    if (progress == null) return true;
    return progress.codEmpresa == company &&
        progress.codSepararEstoque == document &&
        current.codEmpresa == company &&
        current.codSepararEstoque == document &&
        current.situacao == progress.situacao &&
        current.origem == progress.origem &&
        current.codOrigem == progress.codOrigem;
  }

  void _receive(BasicEventModel event, {bool separationEvent = false}) {
    final session = event.session;
    final response = event.data?['ResponseIn'];
    final rows = event.data?['Mutation'];
    if (!_connected ||
        session == null ||
        session.trim().isEmpty ||
        response is! String ||
        response.trim().isEmpty ||
        event.data?['Error'] != null ||
        rows is! List ||
        rows.length != 1 ||
        rows.single is! Map) {
      return;
    }
    final row = rows.single as Map;
    if (separationEvent) {
      final receipt = SeparationFinalization.parse(row);
      if (receipt == null) return;
      final c = receipt.command;
      _enqueue(
        (company: c.company, check: null, operation: c.operation, separation: c.document, route: c.route),
        (session: session, operation: c.operation, receipt: receipt),
      );
      return;
    }
    final company = row['CodEmpresa'],
        check = row['CodConferir'],
        separation = row['CodSepararEstoque'],
        route = row['CodCarrinhoPercurso'],
        user = row['CodUsuario'],
        operation = row['Operacao'];
    if (row.length != 7 ||
        row['Situacao'] != 'CONFERIDO' ||
        company is! int ||
        company <= 0 ||
        check is! int ||
        check <= 0 ||
        separation is! int ||
        separation <= 0 ||
        route is! int ||
        route <= 0 ||
        user is! int ||
        user <= 0 ||
        operation is! String ||
        !_uuid.hasMatch(operation)) {
      return;
    }
    final key = (company: company, check: check, operation: null, separation: separation, route: route);
    final notice = (session: session, operation: operation.toLowerCase(), receipt: null);
    _enqueue(key, notice);
  }

  void _enqueue(_Key key, _Notice notice) {
    final company = key.company;
    if (!_seen.add((company, key.check == null, notice.operation))) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    // Um aviso antigo não pode invalidar a leitura em curso de outra operação.
    _known.remove(key);
    _known[key] = notice;
    unawaited(_read(key, notice, recovery: false));
  }

  Future<SeparateConsultationModel?> _read(_Key key, _Notice notice, {required bool recovery}) async {
    final generation = _generation;
    final request = ++_sequence;
    _reading[key] = request;
    bool current() => generation == _generation && _reading[key] == request && _known[key] == notice && _connected;
    try {
      final expected = notice.receipt;
      if (key.check == null) {
        final (receipt, paths, rows) = await (
          separations.receipt(key.company, key.separation),
          routes.select(
            QueryBuilder()
              ..equals('CodEmpresa', key.company)
              ..equals('CodCarrinhoPercurso', key.route),
          ),
          documents.selectConsultation(
            QueryBuilder()
              ..equals('CodEmpresa', key.company)
              ..equals('CodSepararEstoque', key.separation),
          ),
        ).wait;
        if (!current()) return null;
        final document = rows.single;
        if (document.codEmpresa == key.company && document.codSepararEstoque == key.separation) {
          active.accept(document);
          active.lock?.checkDocument(key.company, key.separation, document.situacao.code);
          if (active.cancelled(key.company, key.separation)) return null;
        }
        final route = paths.single;
        if (document.codEmpresa != key.company ||
            document.codSepararEstoque != key.separation ||
            !const {'OB', 'CP'}.contains(document.origem.code) ||
            route.codEmpresa != key.company ||
            route.codCarrinhoPercurso != key.route ||
            route.origem.code != 'SE' ||
            route.codOrigem != key.separation) {
          throw StateError('Documento ou percurso divergente após alteração da separação.');
        }
        final status = document.situacao.code;
        final origin = document.origem.code;
        // Conferir também avisos recebidos enquanto as três consultas estavam em curso.
        if (expected == null) {
          final announced = _known.entries.where(
            (entry) =>
                entry.key.company == key.company &&
                entry.key.separation == key.separation &&
                entry.key.route == key.route &&
                entry.value.receipt != null,
          );
          if (announced.isNotEmpty &&
              !announced.any(
                (entry) =>
                    entry.value.receipt!.command == receipt?.command && entry.value.receipt!.status == receipt?.status,
              )) {
            throw StateError('O recibo consultado não confirma o F12 anunciado.');
          }
        }
        if (receipt == null && expected == null) {
          final open =
              status == 'SEPARANDO' &&
              route.situacao == ExpeditionCartSituation.emSeparacao &&
              route.dataFinalizacao == null &&
              (route.horaFinalizacao?.trim().isEmpty ?? true);
          if (!open &&
              (notice.operation != 'history' || !SeparationFinalization.compatibleRoute(origin, status, route))) {
            throw StateError('Separação e percurso incompatíveis sem recibo.');
          }
          _publish?.call(document, key.route, null);
          return document;
        }
        if (receipt == null ||
            (expected != null && (receipt.command != expected.command || receipt.status != expected.status)) ||
            !receipt.matches(key.company, key.separation, status, origin, route)) {
          throw StateError('Recibo ou estado divergente da finalização da separação.');
        }
        _known.removeWhere(
          (k, _) =>
              k != key &&
              !_pending.containsKey(k) &&
              k.check == null &&
              k.company == key.company &&
              k.separation == key.separation &&
              (_reading[k] ?? 0) < request,
        );
        // Um recibo encontrado pela consulta do carrinho também deve ser
        // conferido na reconexão, mesmo que o aviso de F12 tenha se perdido.
        if (expected == null) {
          _known.remove(key);
          final command = receipt.command;
          final verified = (
            company: key.company,
            check: null,
            operation: command.operation,
            separation: key.separation,
            route: key.route,
          );
          _known.putIfAbsent(verified, () => (session: null, operation: command.operation, receipt: receipt));
        }
        if (_publish == null || !_published.add((key.company, receipt.command.operation))) return document;
        if (_published.length > 128) _published.remove(_published.first);
        _publish?.call(document, key.route, notice.session);
        return document;
      }
      final (conferences, paths) = await (
        checks.selectConsultation(
          QueryBuilder()
            ..equals('CodEmpresa', key.company)
            ..equals('CodConferir', key.check!),
        ),
        routes.select(
          QueryBuilder()
            ..equals('CodEmpresa', key.company)
            ..equals('CodCarrinhoPercurso', key.route),
        ),
      ).wait;
      if (!current()) return null;
      final check = conferences.single;
      final route = paths.single;
      const open = {'EM CONFERENCIA', 'EM ANDAMENTO'};
      // O percurso pode avançar entre o commit do F12 e a primeira releitura.
      const afterConference = {
        ExpeditionCartSituation.conferindo,
        ExpeditionCartSituation.emEmbalagem,
        ExpeditionCartSituation.embalando,
        ExpeditionCartSituation.embalado,
        ExpeditionCartSituation.emEntrega,
        ExpeditionCartSituation.entregue,
        ExpeditionCartSituation.finalizada,
      };
      final closed = check.situacao.code == 'CONFERIDO' && afterConference.contains(route.situacao);
      final reopened =
          recovery &&
          open.contains(check.situacao.code) &&
          open.contains(route.situacao.code) &&
          route.dataFinalizacao == null &&
          (route.horaFinalizacao?.trim().isEmpty ?? true);
      if (check.codEmpresa != key.company ||
          check.codConferir != key.check ||
          check.origem.code != 'SE' ||
          check.codOrigem != key.separation ||
          check.codCarrinhoPercurso != key.route ||
          route.codEmpresa != key.company ||
          route.codCarrinhoPercurso != key.route ||
          route.origem.code != 'SE' ||
          route.codOrigem != key.separation ||
          (!closed && !reopened)) {
        throw StateError('Conferência e percurso divergentes. Recarregue o documento.');
      }
      final document = (await documents.selectConsultation(
        QueryBuilder()
          ..equals('CodEmpresa', key.company)
          ..equals('CodSepararEstoque', key.separation),
      )).single;
      if (!current()) return null;
      if (document.codEmpresa != key.company || document.codSepararEstoque != key.separation) {
        throw StateError('Separação divergente após F12 de conferência.');
      }
      _publish?.call(document, key.route, notice.session);
      return document;
    } catch (error, stack) {
      if (!current()) return null;
      _seen.remove((key.company, key.check == null, notice.operation));
      AppLogger.warning(
        'Falha ao reler o F12 do documento',
        tag: 'DocumentFinalizationEvents',
        error: error,
        stackTrace: stack,
      );
      return null;
    } finally {
      if (_reading[key] == request) _reading.remove(key);
      _trim();
    }
  }

  void _trim() {
    if (_known.length > 16) {
      final expired = _known.keys.where((k) => !_reading.containsKey(k)).take(_known.length - 16).toList();
      for (final old in expired) {
        _known.remove(old);
      }
    }
  }
}
