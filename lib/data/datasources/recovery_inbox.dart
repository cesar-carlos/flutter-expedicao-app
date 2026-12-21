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
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(prefix))) {
      if (!current()) return;
      try {
        final value = box.get(key)!;
        final row = jsonDecode(value);
        if (row['CodEmpresa'] != company) throw StateError('Empresa divergente no aviso.');
        final line = StockShortageLine(company, row['CodSepararEstoque'], row['Item']);
        bool valid() => current() && box.isOpen && box.get(key) == value;
        _events.add(
          RecoveryNotice(key, line, RecoveryOutcome.values.byName(row['outcome']), valid, () async {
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
