import 'dart:async';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/data/repositories/scan_command.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';

typedef ScanScope = ({String server, int company, int user, String session, int generation});

class PendingScans {
  PendingScans(this.scope, this.stage, this.review, {this.beginEdit, this.command = const ScanCommand()});
  final Future<ScanScope> Function() scope;
  final Future<int> Function(ScanPayload row) stage;
  final Future<bool> Function(ScanPayload row, String? item) review;
  final EditPermission? beginEdit;
  final ScanCommand command;
  final _queues = <String, Future<void>>{};
  final _epochs = <String, int>{};

  Future<Box<String>> _box() => Hive.openBox<String>('pending_se_scans');
  String _prefix(ScanScope s) => '${Uri.encodeComponent(s.server)}/${s.company}/${s.user}/';
  DataFailure _blocked() => DataFailure(
    code: 'SCAN_UNCONFIRMED',
    message: 'Confira a bipagem e o saldo antes de continuar. Reabra o carrinho.',
  );

  Future<void> _check(ScanScope s) async {
    if (await scope() != s) throw _blocked();
  }

  Future<void> recover() async {
    final s = await scope();
    final box = await _box();
    final prefix = _prefix(s);
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(prefix)).toList()) {
      final busy = _queues[key];
      if (busy != null) await busy;
      if (_queues.containsKey(key) || !box.containsKey(key)) continue;
      try {
        await _exclusive(key, () => _resolve(box, key, s));
      } catch (error, stack) {
        AppLogger.warning('Bipagem mantida para revisão', tag: 'PendingScans', error: error, stackTrace: stack);
      }
    }
  }

  Future<void> ensureResolved(int company, int document) async {
    final s = await scope();
    if (s.company != company) throw _blocked();
    final key = '${_prefix(s)}$document';
    final box = await _box();
    if (_queues.containsKey(key)) throw _blocked();
    if (box.containsKey(key)) {
      await _exclusive(key, () => _resolve(box, key, s));
      throw _blocked();
    }
    await _check(s);
  }

  Future<T> _exclusive<T>(String key, Future<T> Function() work) async {
    final previous = _queues[key];
    final done = Completer<void>();
    _queues[key] = done.future;
    final epoch = _epochs[key];
    try {
      if (previous != null) await previous;
      if (epoch != _epochs[key]) throw _blocked();
      return await work();
    } catch (_) {
      _epochs[key] = (_epochs[key] ?? 0) + 1;
      rethrow;
    } finally {
      if (_queues[key] == done.future) {
        _queues.remove(key);
        _epochs.remove(key);
      }
      done.complete();
    }
  }

  Future<String?> _resolve(Box<String> box, String key, ScanScope s) async {
    await _check(s);
    final row = jsonDecode(box.get(key)!) as ScanPayload;
    if (row['CodEmpresa'] != s.company ||
        row['CodUsuario'] != s.user ||
        key != '${_prefix(s)}${row['CodSepararEstoque']}') {
      throw _blocked();
    }
    try {
      validateScan(row);
    } on DataFailure catch (error) {
      // A V51 recusa esses campos antes de registrar o UUID, inclusive no resolver.
      if (error.code != 'SCAN_OUT_OF_RANGE') rethrow;
      final archive = await Hive.openBox<String>('invalid_se_scans');
      await archive.put('$key/${row['Operacao']}', jsonEncode(row));
      await archive.flush();
      await _check(s);
      await box.delete(key);
      AppLogger.warning('Bipagem antiga fora do contrato arquivada', tag: 'PendingScans');
      return null;
    }
    final item = await command.resolve(row, s.session, validate: () async => await scope() == s);
    await _check(s);
    final current = await review(row, item);
    await _check(s);
    await box.delete(key);
    return current ? item : null;
  }

  Future<List<SeparationItemModel>> insert(SeparationItemModel scan) async {
    final allowed = beginEdit?.call(scan.codEmpresa, scan.codSepararEstoque);
    final s = await scope();
    if (s.company != scan.codEmpresa ||
        s.user != scan.codSeparador ||
        s.session != scan.sessionId ||
        s.server.isEmpty ||
        s.session.isEmpty ||
        allowed?.call() == false) {
      throw _blocked();
    }
    final key = '${_prefix(s)}${scan.codSepararEstoque}';
    return _exclusive(key, () async {
      final box = await _box();
      await _check(s);
      if (box.containsKey(key)) {
        await _resolve(box, key, s);
        throw _blocked();
      }
      final row = <String, dynamic>{
        'CodEmpresa': s.company,
        'CodSepararEstoque': scan.codSepararEstoque,
        'CodCarrinhoPercurso': scan.codCarrinhoPercurso,
        'ItemCarrinhoPercurso': scan.itemCarrinhoPercurso,
        'CodUsuario': s.user,
        'Operacao': const Uuid().v4(),
        'CodProduto': scan.codProduto,
        'CodUnidadeMedida': scan.codUnidadeMedida,
        'Quantidade': scan.exactQuantity.wireValue,
      };
      row['CodCarrinho'] = await stage(row);
      validateScan(row);
      await _check(s);
      if (allowed?.call() == false) throw _blocked();
      await box.put(key, jsonEncode(row));
      await box.flush();
      var emitted = false;
      String item;
      try {
        await _check(s);
        item = await command.send(row, s.session, () {
          if (allowed?.call() == false) throw _blocked();
          emitted = true;
        });
      } catch (error) {
        // INVALID_PAYLOAD é uma recusa anterior à transação. Timeout e
        // falhas de transporte continuam exigindo resolução pelo UUID.
        if (!emitted || (error is DataError && error.code == 'INVALID_PAYLOAD')) {
          await box.delete(key);
          rethrow;
        }
        final applied = await _resolve(box, key, s);
        if (applied == null) rethrow;
        item = applied;
      }
      await _check(s);
      if (box.containsKey(key)) await box.delete(key);
      if (allowed?.call() == false) throw _blocked();
      return [scan.copyWith(item: item)];
    });
  }
}
