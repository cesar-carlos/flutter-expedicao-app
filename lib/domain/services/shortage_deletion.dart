import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/separation_line_edits.dart';

/// A lixeira não tem UUID de comando. Somente consultas podem encerrar a revisão.
class ShortageDeletion {
  static const event = 'separacao.item.delete';
  final IStockShortagePendingStore store;
  final IRecoveryInbox inbox;
  final SeparationLineEdits edits;
  final Future<void> Function(Map<String, dynamic>) prove;
  final Future<void> Function(StockShortageCommand, bool, bool Function()) review;
  final _running = <String, Future<void>>{};

  ShortageDeletion(this.store, this.inbox, this.edits, this.prove, this.review);

  static const pending = StockShortageFailure(
    'Exclusão de falta sem comprovação. Confira a pendência antes de continuar.',
    code: 'QE_PENDING',
  );

  Future<void> run(
    String scope,
    StockShortageLine line,
    StockShortageCommand command,
    bool Function() current, {
    Future<void> Function(void Function())? send,
    bool background = false,
  }) async {
    final key = '$scope/${line.key}';
    final previous = _running[key];
    if (previous != null) {
      if (send != null) throw pending;
      try {
        await previous;
      } on Object {
        // A conexão pode ter mudado. A nova sessão só consulta a tentativa preservada.
        if (!current()) throw pending;
      }
      if (await store.read(scope, line) == null) throw pending;
      if (_running.containsKey(key)) throw pending;
    }
    final release = edits.acquire(line.company, line.separation, line.item, shortage: true);
    try {
      await (_running[key] = _run(scope, line, command, current, send, background));
    } finally {
      _running.remove(key);
      release();
    }
  }

  Future<void> _run(
    String scope,
    StockShortageLine line,
    StockShortageCommand command,
    bool Function() current,
    Future<void> Function(void Function())? send,
    bool background,
  ) async {
    final row = command.payload;
    final login = command.loginId;
    if (command.event != event ||
        login == null ||
        login <= 0 ||
        !current() ||
        line.fields.entries.any((e) => row[e.key] != e.value)) {
      throw pending;
    }
    Future<void> verify({bool requireCurrent = true}) async {
      final saved = await store.read(scope, line);
      if ((requireCurrent && !current()) ||
          saved?.event != event ||
          saved?.loginId != login ||
          saved!.payload.length != row.length ||
          row.entries.any((e) => saved.payload[e.key] != e.value)) {
        throw pending;
      }
    }

    Object? uncertain;
    if (send != null) {
      if (await store.read(scope, line) != null || !current()) throw pending;
      await store.write(scope, line, command);
      var emitted = false;
      try {
        await verify();
        await send(() {
          if (!current()) throw pending;
          emitted = true;
        });
      } catch (error) {
        if (!emitted || const {'50090', '50092'}.contains(AppFailure.fromCaught(error).code)) {
          await verify(requireCurrent: false);
          await store.remove(scope, line);
          rethrow;
        }
        uncertain = error;
      }
    }
    await verify();
    await prove(row);
    await verify();
    await review(command, background, current);
    await verify();
    await prove(row);
    await verify();
    final notify = send == null || uncertain != null;
    if (notify) {
      await inbox.save(
        scope,
        login,
        line,
        'qe-${row['Ocorrencia']}-${row['ItemMarca']}',
        RecoveryOutcome.shortageRemoved,
      );
      await verify();
    }
    await store.remove(scope, line);
    if (notify && current()) await inbox.restore(scope, line.company, login, current);
    if (uncertain != null) {
      throw const StockShortageFailure(
        'Marca removida e saldo conferido. Não foi possível confirmar a autoria da exclusão.',
      );
    }
  }
}
