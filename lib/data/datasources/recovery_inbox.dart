import 'dart:async';
import 'dart:convert';
import 'package:data7_expedicao/core/utils/app_logger.dart';

import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:hive/hive.dart';

class RecoveryInbox implements IRecoveryInbox {
  final _events = StreamController<RecoveryNotice>();
  @override
  Stream<RecoveryNotice> get results => _events.stream;

  Future<Box<String>> _box() => Hive.openBox<String>('se_recovery_notices');
  String _prefix(String scope, int company, int login) => '${Uri.encodeComponent(scope)}/$company/$login/';

  @override
  Future<void> save(String scope, int login, StockShortageLine line, String uuid, RecoveryOutcome outcome) async {
    final box = await _box();
    await box.put(
      '${_prefix(scope, line.company, login)}${uuid.toLowerCase()}',
      jsonEncode({...line.fields, 'outcome': outcome.name}),
    );
    await box.flush();
  }

  @override
  Future<void> restore(String scope, int company, int login, bool Function() current) async {
    final box = await _box();
    final prefix = _prefix(scope, company, login);
    final scans = await Hive.openBox<String>('pending_se_scans');
    final shortages = await Hive.openBox<String>('stock_shortage_pending');
    await Future.wait([scans.flush(), shortages.flush()]);
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(prefix))) {
      if (!current()) return;
      try {
        final value = box.get(key)!;
        final row = jsonDecode(value);
        if (row['CodEmpresa'] != company) throw StateError('Empresa divergente no aviso.');
        final line = StockShortageLine(company, row['CodSepararEstoque'], row['Item']);
        final outcome = RecoveryOutcome.values.byName(row['outcome']);
        final f9 =
            outcome == RecoveryOutcome.shortageArchivedApplied ||
            outcome == RecoveryOutcome.shortageArchivedSealed ||
            outcome == RecoveryOutcome.shortageRemoved ||
            outcome == RecoveryOutcome.shortageApplied ||
            outcome == RecoveryOutcome.shortageSealed;
        final split = scope.lastIndexOf('|');
        final pending = f9 ? shortages : scans;
        final pendingKey = f9
            ? '${Uri.encodeComponent(scope)}/${line.key}'
            : '${Uri.encodeComponent(scope.substring(0, split))}/$company/${scope.substring(split + 1)}/${line.separation}';
        // Uma queda pode separar a gravação do aviso e a baixa da pendência.
        bool valid() {
          if (!current() || !box.isOpen || box.get(key) != value || !pending.isOpen) return false;
          final raw = pending.get(pendingKey);
          if (raw == null) return true;
          try {
            final uuid = jsonDecode(raw)[f9 ? 'payload' : 'command']['Operacao'];
            return uuid is String && uuid.isNotEmpty && uuid.toLowerCase() != key.substring(prefix.length);
          } catch (_) {
            return false;
          }
        }

        if (!valid()) continue;
        _events.add(
          RecoveryNotice(key, line, outcome, valid, () async {
            if (!valid()) return;
            await box.delete(key);
            await box.flush();
          }),
        );
      } catch (error, stack) {
        // Manter o registro no Hive para diagnóstico sem expor conteúdo da operação.
        AppLogger.warning(
          'Aviso inválido preservado para revisão (${error.runtimeType}).',
          tag: 'RecoveryInbox',
          stackTrace: stack,
        );
      }
    }
  }
}
