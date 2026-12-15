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
typedef _Notice = ({String session, String operation, SeparationFinalization? receipt});
typedef DocumentRefresh = void Function(SeparateConsultationModel document, int route, String session);

/// O F12 não altera os estágios nem transforma a separação em CONFERIDO.
class DocumentFinalizationEvents {
  DocumentFinalizationEvents(this.events, this.socket, this.checks, this.routes, this.documents, this.separations);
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
  final _reading = <_Key, Object>{};
  final _seen = <(int, bool, String)>{};
  DocumentRefresh? _publish;
  String? _user;
  int _generation = 0;
  bool _connected = false;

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
        event: Event.update,
        callback: (event) => _receive(event, separationEvent: true),
      ),
    );
    socket.addListener(_connectionChanged);
    _connectionChanged();
  }

  void stop() {
    socket.removeListener(_connectionChanged);
    events.unsubscribe(_id);
    events.unsubscribe('$_id-se');
    _publish = null;
    _connected = false;
    _generation++;
  }

  void _connectionChanged() {
    if (_user != socket.userId) {
      _user = socket.userId;
      _known.clear();
      _seen.clear();
      _generation++;
    }
    if (_connected == socket.isConnected) return;
    _connected = socket.isConnected;
    _generation++;
    if (_connected) unawaited(_recover(_generation));
  }

  Future<void> _recover(int generation) async {
    // Revalida primeiro os documentos mais recentes sem disparar uma rajada de consultas.
    for (final entry in _known.entries.toList().reversed) {
      if (generation != _generation) return;
      if (_known[entry.key] != entry.value) continue;
      await _read(entry.key, entry.value, recovery: true);
    }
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

  Future<void> _read(_Key key, _Notice notice, {required bool recovery}) async {
    final generation = _generation;
    final request = Object();
    _reading[key] = request;
    bool current() => generation == _generation && _known[key] == notice && _connected;
    try {
      final expected = notice.receipt;
      if (expected != null) {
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
        if (!current()) return;
        final document = rows.single;
        if (receipt == null ||
            receipt.command != expected.command ||
            receipt.status != expected.status ||
            !receipt.matches(
              document.codEmpresa,
              document.codSepararEstoque,
              document.situacao.code,
              document.origem.code,
              paths.single,
            )) {
          throw StateError('Recibo ou estado divergente da finalização da separação.');
        }
        _known.removeWhere(
          (k, _) =>
              k != key &&
              k.check == null &&
              k.company == key.company &&
              k.separation == key.separation &&
              !_reading.containsKey(k),
        );
        _publish?.call(document, key.route, notice.session);
        return;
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
      if (!current()) return;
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
      if (!current()) return;
      if (document.codEmpresa != key.company || document.codSepararEstoque != key.separation) {
        throw StateError('Separação divergente após F12 de conferência.');
      }
      _publish?.call(document, key.route, notice.session);
    } catch (error, stack) {
      if (!current()) return;
      _seen.remove((key.company, key.check == null, notice.operation));
      AppLogger.warning(
        'Falha ao reler o F12 do documento',
        tag: 'DocumentFinalizationEvents',
        error: error,
        stackTrace: stack,
      );
    } finally {
      if (_reading[key] == request) _reading.remove(key);
      if (_known.length > 16) {
        final expired = _known.keys.where((k) => !_reading.containsKey(k)).take(_known.length - 16).toList();
        for (final old in expired) {
          _known.remove(old);
        }
      }
    }
  }
}
