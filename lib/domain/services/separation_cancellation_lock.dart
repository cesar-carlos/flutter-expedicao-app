import 'dart:async';

import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';

typedef SeparationKey = (int, int);
typedef ReadCancellationLock = Future<CancellationStatus> Function(int company, int document);

class CancellationStatus {
  final int company;
  final int document;
  final String status;
  final bool locked;
  final int seconds;
  const CancellationStatus._(this.company, this.document, this.status, this.locked, this.seconds);

  factory CancellationStatus.parse(Map row) {
    final company = row['CodEmpresa'];
    final document = row['CodSepararEstoque'];
    final status = row['Situacao'];
    final locked = row['Bloqueado'];
    final seconds = row['SegundosRestantes'];
    if (row.length != 5 ||
        company is! int ||
        company <= 0 ||
        document is! int ||
        document <= 0 ||
        status is! String ||
        status != status.toUpperCase() ||
        status == ExpeditionSituation.naoLocalizada.code ||
        (!ExpeditionSituation.isValidSituation(status) &&
            !const {'EM CONFERENCIA', 'EM ANDAMENTO', 'EM EMBALAGEM', 'EM ENTREGA'}.contains(status)) ||
        locked is! bool ||
        seconds is! int ||
        seconds < 0 ||
        seconds > 10 ||
        (!locked && seconds != 0)) {
      throw const FormatException('Estado de cancelamento inválido.');
    }
    return CancellationStatus._(company, document, status, locked, seconds);
  }
}

enum CancellationPhase { checking, locked, failed, readOnly, cancelled }

/// O relógio só agenda a leitura. Apenas o servidor libera a edição.
class SeparationCancellationLock {
  final ReadCancellationLock read;
  final void Function() changed;
  final void Function(int, int) terminal;
  SeparationCancellationLock(this.read, this.changed, this.terminal);

  final _phases = <SeparationKey, CancellationPhase>{};
  final _timers = <SeparationKey, Timer>{};
  final _released = <SeparationKey>{};
  final _requests = <SeparationKey, int>{};
  final _noticeReads = <SeparationKey, (int, bool)>{};
  final _repeatNotice = <SeparationKey, String>{};
  final _invalidated = <SeparationKey, int>{};
  int _serial = 0;
  int _connection = 0;
  bool _online = false;
  CancellationPhase? phase(int company, int document) => _phases[(company, document)];
  int revision(int company, int document) => _invalidated[(company, document)] ?? 0;
  Set<SeparationKey> get pending => _phases.keys.where((k) => _phases[k] != CancellationPhase.cancelled).toSet();

  void connection(bool online, {bool reset = false}) {
    _online = online;
    _connection++;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _released.clear();
    _requests.clear();
    _noticeReads.clear();
    _repeatNotice.clear();
    if (reset) {
      _invalidated.clear();
      _phases.clear();
    }
  }

  void cancel(int company, int document) {
    final key = (company, document);
    if (_phases[key] == CancellationPhase.cancelled) return;
    _requests.remove(key);
    _timers.remove(key)?.cancel();
    _released.remove(key);
    _phases[key] = CancellationPhase.cancelled;
    _invalidated[key] = ++_serial;
    changed();
  }

  void receive(CancellationStatus row) {
    final key = (row.company, row.document);
    if (!_online || _phases[key] == CancellationPhase.cancelled) return;
    if (row.status != 'CANCELADA') {
      // Uma repetição não deve reiniciar os dez segundos. Se houve outra
      // reserva, a consulta no primeiro prazo confirma e reagenda a espera.
      if (row.locked && _timers.containsKey(key)) return;
      // Agrupe apenas avisos do mesmo tipo e da mesma consulta em andamento.
      if (_noticeReads[key] == (_requests[key], row.locked)) {
        _repeatNotice[key] = row.status;
        return;
      }
      // Sem identificador da reserva, um aviso após liberação pode ser antigo.
      // Suspenda a edição já e confirme o prazo atual diretamente no servidor.
      if (row.locked && _released.contains(key)) {
        unawaited(_refresh(row.company, row.document, noticeLocked: true));
        return;
      }
    }
    _requests.remove(key);
    _timers.remove(key)?.cancel();
    if (row.status == 'CANCELADA' || row.locked) {
      _apply(key, row);
    } else {
      // A liberação pode pertencer a outra janela de cancelamento.
      unawaited(_refresh(row.company, row.document, noticeLocked: false));
    }
  }

  // A releitura do documento pode restringir a edição, nunca liberá-la.
  void checkDocument(int company, int document, String status) {
    final key = (company, document);
    if (_phases[key] == CancellationPhase.cancelled || _editable(status)) return;
    if (status == 'CANCELADA') {
      cancel(company, document);
      terminal(company, document);
      return;
    }
    _requests.remove(key);
    // A situação restringe a edição, mas a reserva ainda deve ser consultada no vencimento.
    _released.remove(key);
    _invalidated[key] = ++_serial;
    _phases[key] = CancellationPhase.readOnly;
    changed();
  }

  static bool _editable(String status) => status == 'AGUARDANDO' || status == 'SEPARANDO';

  void _apply(SeparationKey key, CancellationStatus row) {
    if (row.status == 'CANCELADA') {
      cancel(key.$1, key.$2);
      terminal(key.$1, key.$2);
      return;
    }
    if (row.locked) {
      _released.remove(key);
      _invalidated[key] = ++_serial;
      _phases[key] = CancellationPhase.locked;
      _timers.remove(key)?.cancel();
      _timers[key] = Timer(Duration(seconds: row.seconds == 0 ? 1 : row.seconds), () {
        _timers.remove(key);
        unawaited(refresh(key.$1, key.$2));
      });
      changed();
    } else {
      if (!_editable(row.status)) {
        checkDocument(key.$1, key.$2, row.status);
        return;
      }
      _released.add(key);
      if (_phases.remove(key) != null) changed();
    }
  }

  Future<bool> refresh(int company, int document, {bool beforeWrite = false}) =>
      _refresh(company, document, beforeWrite: beforeWrite);

  Future<bool> _refresh(int company, int document, {bool beforeWrite = false, bool? noticeLocked}) async {
    final key = (company, document);
    if (_phases[key] == CancellationPhase.cancelled || (beforeWrite && _phases.containsKey(key))) return false;
    final serial = ++_serial;
    final connection = _connection;
    final epoch = revision(company, document);
    if (!beforeWrite) {
      _requests[key] = serial;
      _repeatNotice.remove(key);
      if (noticeLocked != null) _noticeReads[key] = (serial, noticeLocked);
    }
    bool current() =>
        connection == _connection && (beforeWrite ? epoch == revision(company, document) : _requests[key] == serial);
    _timers.remove(key)?.cancel();
    if (!beforeWrite) {
      _phases[key] = CancellationPhase.checking;
      _invalidated[key] = serial;
      changed();
    }
    try {
      if (!_online) throw StateError('Servidor desconectado.');
      final row = await read(company, document);
      if ((row.company, row.document) != key) throw const FormatException('Separação divergente.');
      // Um cancelamento confirmado continua definitivo na mesma conexão.
      if (!current() &&
          (connection != _connection || row.status != 'CANCELADA' || _phases[key] == CancellationPhase.cancelled)) {
        return false;
      }
      // Uma repetição já confirmada não exige outra consulta. Se o último
      // aviso diverge, mantenha a edição suspensa até a releitura.
      final repeated = _repeatNotice[key];
      if (row.status != 'CANCELADA' && repeated != null) {
        if (noticeLocked != row.locked || repeated != row.status) return false;
        _repeatNotice.remove(key);
      }
      _apply(key, row);
      return !_phases.containsKey(key);
    } catch (error, stack) {
      if (current()) {
        _phases[key] = CancellationPhase.failed;
        _invalidated[key] = ++_serial;
        changed();
        onError?.call(error, stack);
      }
      return false;
    } finally {
      if (_noticeReads[key]?.$1 == serial) _noticeReads.remove(key);
      if (_requests[key] == serial) {
        _requests.remove(key);
        if (_repeatNotice.remove(key) != null) {
          unawaited(_refresh(company, document, noticeLocked: noticeLocked));
        }
      }
    }
  }

  void Function(Object, StackTrace)? onError;
}
