import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:crypto/crypto.dart';
import 'dart:async';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/repositories/i_reviewed_scan_repository.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/data/repositories/scan_review.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/data/repositories/scan_command.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';

typedef ScanScope = ({String server, int company, int user, int login, String session, int generation});

class PendingScans {
  PendingScans(
    this.scope,
    this.stage,
    this.review, {
    required this.confirmRecovery,
    required this.inbox,
    required this.isCurrent,
    this.archiveCancelled,
    this.beginEdit,
    this.command = const ScanCommand(),
  });
  final Future<ScanScope> Function() scope;
  final Future<int> Function(ScanPayload row) stage;
  final Future<ScanBalance> Function(ScanPayload row, String? item) review;
  final Future<void> Function(int company, int document, SeparateItemModel? localScan) confirmRecovery;
  final IRecoveryInbox inbox;
  final bool Function(ScanScope) isCurrent;
  final Future<String?> Function(String, int, ScanPayload, String?, String?, bool Function())? archiveCancelled;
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
    if (s.login <= 0 || await scope() != s || !isCurrent(s)) throw _blocked();
  }

  Future<bool> recover({int? company, int? document}) async {
    final s = await scope();
    if (company != null && company != s.company) return false;
    final box = await _box();
    final prefix = _prefix(s);
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(prefix)).toList()) {
      if (document != null && key != '$prefix$document') continue;
      final busy = _queues[key];
      if (busy != null) await busy;
      if (_queues.containsKey(key) || !box.containsKey(key)) continue;
      try {
        await _exclusive(key, () => _resolve(box, key, s));
      } catch (error, stack) {
        AppLogger.warning('Bipagem mantida para revisão', tag: 'PendingScans', error: error, stackTrace: stack);
      }
    }
    return isCurrent(s) &&
        !box.keys.whereType<String>().any(
          (key) => document == null ? key.startsWith(prefix) : key == '$prefix$document',
        );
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

  String _checksum(ScanPayload saved) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            saved['version'],
            saved['command'],
            saved['login'],
            saved['demandItem'],
            saved.containsKey('item'),
            saved['item'],
          ]),
        ),
      )
      .toString();

  String _encode(ScanPayload saved) {
    saved['version'] = 51;
    saved['checksum'] = _checksum(saved);
    return jsonEncode(saved);
  }

  Future<void> _resolve(Box<String> box, String key, ScanScope s) async {
    await _check(s);
    final original = box.get(key)!;
    final saved = jsonDecode(original) as ScanPayload;
    if (saved['login'] != s.login || saved['command'] is! ScanPayload) {
      throw DataFailure(
        code: 'SCAN_UNCONFIRMED',
        message: 'Login original da bipagem ausente ou divergente. Confira a pendência antes de continuar.',
      );
    }
    final row = saved['command'] as ScanPayload;
    if (row['CodEmpresa'] != s.company ||
        row['CodUsuario'] != s.user ||
        key != '${_prefix(s)}${row['CodSepararEstoque']}') {
      throw _blocked();
    }
    validateScan(row);
    final legacy = !saved.containsKey('version') && !saved.containsKey('checksum');
    if (!legacy && (saved['version'] != 51 || saved['checksum'] != _checksum(saved))) {
      throw DataFailure(
        code: 'SCAN_UNCONFIRMED',
        message: 'Pendência de bipagem inconsistente. Preserve os dados e solicite revisão do UUID.',
      );
    }
    final item = !legacy && saved.containsKey('item')
        ? saved['item'] as String?
        : await command.resolve(row, s.session, validate: () async => await scope() == s && isCurrent(s));
    if (item != null && !validScanItem(item)) throw _blocked();
    await _complete(box, key, s, saved, item, original, notify: true);
    return;
  }

  Future<ScanBalance?> _complete(
    Box<String> box,
    String key,
    ScanScope s,
    ScanPayload saved,
    String? item,
    String original, {
    required bool notify,
    bool local = false,
  }) async {
    await _check(s);
    final row = saved['command'] as ScanPayload;
    if (box.get(key) != original) throw _blocked();
    saved['item'] = item;
    final decision = _encode(saved);
    await box.put(key, decision);
    await box.flush();
    await _check(s);
    final owner = '${s.server}|${s.user}';
    final archive = archiveCancelled;
    if (archive != null && (notify || !local)) {
      final demand = await archive(
        owner,
        s.login,
        row,
        item,
        saved['demandItem'] as String?,
        () => isCurrent(s) && box.get(key) == decision,
      );
      await _check(s);
      if (box.get(key) != decision) throw _blocked();
      if (demand != null) {
        await inbox.save(
          owner,
          s.login,
          StockShortageLine(s.company, row['CodSepararEstoque'], demand),
          row['Operacao'],
          item == null ? RecoveryOutcome.scanArchivedSealed : RecoveryOutcome.scanArchivedApplied,
        );
        await _check(s);
        if (box.get(key) != decision) throw _blocked();
        await box.delete(key);
        await inbox.restore(owner, s.company, s.login, () => isCurrent(s));
        return null;
      }
    }
    final balance = await review(row, item);
    if (saved['demandItem'] != null && saved['demandItem'] != balance.line.item) throw _blocked();
    await _check(s);
    if (box.get(key) != decision) throw _blocked();
    final inform = notify || !balance.active;
    try {
      await confirmRecovery(s.company, row['CodSepararEstoque'] as int, local && balance.active ? balance.line : null);
    } catch (error, stack) {
      AppLogger.warning('Saldo da bipagem pendente nas telas', tag: 'PendingScans', error: error, stackTrace: stack);
      throw _blocked();
    }
    await _check(s);
    if (box.get(key) != decision) throw _blocked();
    if (inform) {
      final outcome = item == null
          ? RecoveryOutcome.scanSealed
          : balance.active
          ? RecoveryOutcome.scanApplied
          : balance.present
          ? RecoveryOutcome.scanClosed
          : RecoveryOutcome.scanRemoved;
      await inbox.save(
        owner,
        s.login,
        StockShortageLine(s.company, row['CodSepararEstoque'], balance.line.item),
        row['Operacao'],
        outcome,
      );
      await _check(s);
    }
    if (box.get(key) != decision) throw _blocked();
    await box.delete(key);
    if (inform) await inbox.restore(owner, s.company, s.login, () => isCurrent(s));
    return balance;
  }

  Future<List<SeparationItemModel>> insert(SeparationItemModel scan) async => [(await insertReviewed(scan)).scan];

  Future<ReviewedScan> insertReviewed(SeparationItemModel scan, {String? demandItem}) async {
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
      final saved = <String, dynamic>{'command': row, 'login': s.login, 'demandItem': ?demandItem};
      final original = _encode(saved);
      await box.put(key, original);
      await box.flush();
      var emitted = false;
      String? item;
      var recovered = false;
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
        await _check(s);
        recovered = true;
        item = await command.resolve(row, s.session, validate: () async => await scope() == s && isCurrent(s));
      }
      final balance = await _complete(box, key, s, saved, item, original, notify: recovered, local: true);
      await _check(s);
      if (item == null || balance == null || !balance.active || allowed?.call() == false) throw _blocked();
      return (scan: scan.copyWith(item: item), balance: balance.line);
    });
  }
}
