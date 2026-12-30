import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:data7_expedicao/domain/services/recovery_blocks.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';

typedef EditPermission = bool Function() Function(int company, int document);

typedef ActiveDocuments = Iterable<SeparateConsultationModel> Function();

class ActiveSeparations {
  Future<void> Function(int, int)? checkScans;
  RecoveryGuard? recovery;
  void enableRecovery(
    Future<RecoveryBlocks> Function(int, int) read,
    Future<int> Function(int, int, int, String) stageCart,
  ) {
    recovery = RecoveryGuard(read, stageCart, _notify);
  }

  SeparationCancellationLock? lock;
  void enableLock(
    ReadCancellationLock read,
    void Function(int, int) terminal,
    void Function(Object, StackTrace) onError,
  ) {
    lock = SeparationCancellationLock(read, _notify, terminal)..onError = onError;
  }

  int revision(int company, int id) => lock?.revision(company, id) ?? 0;
  bool temporary(int company, int id) => lock?.phase(company, id) != null && !cancelled(company, id);

  final _balances = <Object, void Function(int, int)>{};
  void watchBalance(Object owner, void Function(int, int) listener) => _balances[owner] = listener;
  void balanceChanged(int company, int document) {
    for (final listener in _balances.values.toList()) {
      listener(company, document);
    }
  }

  final _sources = <Object, ActiveDocuments>{};

  void watch(Object owner, ActiveDocuments documents) => _sources[owner] = documents;
  // O cancelamento do documento é terminal, inclusive se chegar uma página antiga.
  final _cancelled = <(int, int), SeparateConsultationModel>{};
  final _checking = <(int, int)>{};
  final _failedChecks = <SeparationKey>{};
  final _editing = <Object, (int, int)>{};
  final _listeners = <Object, void Function()>{};

  Future<void> Function(int, int)? revalidate;

  void observe(Object owner, void Function() changed) => _listeners[owner] = changed;
  void edit(Object owner, int company, int document) => _editing[owner] = (company, document);
  Set<(int, int)> get editing => _editing.values.toSet();

  bool cancelled(int company, int document) =>
      _cancelled.containsKey((company, document)) || lock?.phase(company, document) == CancellationPhase.cancelled;
  bool blocked(int company, int document) =>
      cancelled(company, document) || temporary(company, document) || _checking.contains((company, document));
  SeparateConsultationModel current(SeparateConsultationModel row) {
    if (!cancelled(row.codEmpresa, row.codSepararEstoque)) return row;
    return _cancelled.putIfAbsent((
      row.codEmpresa,
      row.codSepararEstoque,
    ), () => SeparateConsultationModel.fromJson({...row.toJson(), 'Situacao': 'CANCELADA'}));
  }

  void accept(SeparateConsultationModel row) {
    if (row.situacao.code != 'CANCELADA' || row.codEmpresa <= 0 || row.codSepararEstoque <= 0) return;
    final key = (row.codEmpresa, row.codSepararEstoque);
    if (_cancelled.containsKey(key)) return;
    _cancelled[key] = row;
    _checking.remove(key);
    _failedChecks.remove(key);
    lock?.cancel(row.codEmpresa, row.codSepararEstoque);
    _notify();
  }

  // Chamado depois da espera pelo socket e antes de marcar o envio da operação.
  // Consultas e resolução de UUID continuam disponíveis para a recuperação.
  int _connection = 0;
  int _identity = 0;
  int get identity => _identity;
  SeparationKey? _target(String event, Map<String, dynamic> row) {
    final route =
        event.startsWith('carrinho.percurso.') &&
        row['Origem'] == 'SE' &&
        const {'insert', 'update', 'delete'}.contains(event.split('.').last);
    if (!route &&
        !const {
          'separar.insert',
          'separar.update',
          'separar.delete',
          'separacao.item.update',
          'separacao.iniciar',
          'separacao.finalizar',
          'separacao.carrinho.abrir',
          'separacao.carrinho.salvar',
          'separacao.carrinho.cancelar',
          'separacao.item.insert',
          'separacao.item.bipar',
          'separacao.item.delete',
          'separacao.falta.registro',
          'separacao.falta.correcao',
        }.contains(event)) {
      return null;
    }
    final company = row['CodEmpresa'];
    final id = row[route ? 'CodOrigem' : 'CodSepararEstoque'];
    if (company is! int || company <= 0 || id is! int || id <= 0) {
      throw const FormatException('Empresa ou separação inválida para a gravação.');
    }
    return (company, id);
  }

  OperatorAccess? access;

  bool Function() beginEdit(int company, int document) {
    final connection = _connection;
    final session = SessionGeneration.current;
    final previous = revision(company, document);
    final cycle = recovery?.revision((company, document));
    final profile = access?.revision;
    final allowed = !blocked(company, document) && (access?.permits(company) ?? true);
    return () =>
        allowed &&
        profile == access?.revision &&
        (access?.permits(company) ?? true) &&
        session == SessionGeneration.current &&
        !SessionGeneration.changingServer &&
        connection == _connection &&
        previous == revision(company, document) &&
        cycle == recovery?.revision((company, document)) &&
        !blocked(company, document);
  }

  Future<bool> verifyMutation(String event, Map<String, dynamic> row) async {
    final key = _target(event, row);
    if (key == null) return true;
    final allowed = beginEdit(key.$1, key.$2);
    if (!allowed()) return false;
    if (event != 'separacao.item.bipar' &&
        (event.startsWith('separacao.carrinho.') ||
            event.startsWith('separacao.item.') ||
            event.startsWith('separacao.falta.') ||
            event == 'separacao.finalizar')) {
      await checkScans?.call(key.$1, key.$2);
    }
    await recovery?.verify(key, event, row);
    if (!allowed()) return false;
    return lock == null || await lock!.refresh(key.$1, key.$2, beforeWrite: true);
  }

  void Function()? prepareMutation(String event, Map<String, dynamic> row) {
    final profile = access;
    if (profile != null && event.startsWith('separacao.') && event.endsWith('.resolver')) {
      final revision = profile.revision;
      final company = row['CodEmpresa'];
      final user = row['CodUsuario'];
      final sector = row['CodSetorEstoqueUsuario'];
      bool confirmed() =>
          company is int &&
          user is int &&
          (sector == null || sector is int) &&
          profile.matches(company, user, sector: sector as int?);
      final allowed = confirmed();
      return () {
        if (!allowed || revision != profile.revision || !confirmed()) {
          throw StateError('Confirme o operador antes de resolver a pendência.');
        }
      };
    }
    final key = _target(event, row);
    if (key == null) return null;
    final (company, id) = key;
    final allowed = beginEdit(company, id);
    return () {
      if (!allowed()) {
        throw StateError(
          cancelled(company, id) ? 'Separação cancelada pelo ERP.' : 'Revalide a separação após reconectar.',
        );
      }
    };
  }

  void suspendEditors() {
    _connection++;
    recovery?.reset();
    _failedChecks.clear();
    _checking.addAll(editing);
    for (final key in editing) {
      balanceChanged(key.$1, key.$2);
    }
    _notify();
  }

  bool needsDocument(int company, int document) => _checking.contains((company, document));

  bool verificationFailed(int company, int document) => _failedChecks.contains((company, document));

  void failVerification(int company, int document) {
    if (needsDocument(company, document) && _failedChecks.add((company, document))) _notify();
  }

  void verified(int company, int document) {
    _failedChecks.remove((company, document));
    if (_checking.remove((company, document))) _notify();
  }

  void _notify() {
    for (final owner in _listeners.keys.toList()) {
      _listeners[owner]?.call();
    }
  }

  void clear() {
    recovery?.reset();
    lock?.connection(false, reset: true);
    _identity++;
    _connection++;
    revalidate = null;
    _balances.clear();
    _sources.clear();
    _checking.clear();
    _failedChecks.clear();
    _editing.clear();
    _cancelled.clear();
    _notify();
    _listeners.clear();
  }

  void remove(Object owner) {
    _balances.remove(owner);
    _sources.remove(owner);
    _editing.remove(owner);
    _listeners.remove(owner);
  }

  List<SeparateConsultationModel> snapshot() {
    final unique = <(int, int), SeparateConsultationModel>{};
    for (final source in _sources.values.toList()) {
      for (final row in source()) {
        final key = (row.codEmpresa, row.codSepararEstoque);
        if (row.situacao.code == 'SEPARANDO' || !unique.containsKey(key)) unique[key] = row;
      }
    }
    return unique.values.toList();
  }
}
