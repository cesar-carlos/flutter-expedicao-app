import 'dart:convert';

import 'package:hive/hive.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/results/index.dart';

typedef CartScope = ({String server, int user, String session});
typedef PendingCheck = Future<bool> Function(Map<String, dynamic> record, {required bool confirmed});

/// Uma pendência por documento e operador. Nunca guarda uma função de reenvio.
class PendingCartStore {
  PendingCartStore(this.scope, this.check);
  final Future<CartScope> Function() scope;
  final PendingCheck check;
  final _busy = <String>{};
  final _sending = <String, CartScope>{};
  final _queued = <String, CartScope>{};
  Future<Box<String>>? _opening;
  Future<Box<String>> _box() async {
    try {
      return await (_opening ??= Hive.openBox<String>('pending_se_carts'));
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  String _prefix(CartScope s) => '${Uri.encodeComponent(s.server)}/${s.user}/';
  DataFailure _blocked() => DataFailure(
    message: 'Carrinho pendente ou conexão alterada. Recarregue a separação antes de confirmar novamente.',
    code: 'CART_PENDING',
  );

  Future<void> ensureResolved(int company, int document) async {
    final s = await scope();
    final key = '${_prefix(s)}$company/$document';
    final box = await _box();
    if (_busy.contains(key)) throw _blocked();
    if (box.containsKey(key)) {
      await _recover(box, key, s);
      // A tela ainda contém os dados anteriores à releitura.
      throw _blocked();
    }
  }

  Future<void> recover() async {
    final s = await scope();
    final box = await _box();
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(_prefix(s))).toList()) {
      if (await scope() != s) return;
      try {
        await _recover(box, key, s);
      } catch (error, stack) {
        AppLogger.warning('Pendência de carrinho mantida', tag: 'PendingCartStore', error: error, stackTrace: stack);
      }
    }
  }

  Future<void> _recover(Box<String> box, String key, CartScope s) async {
    if (!_busy.add(key)) {
      if (_sending[key] != null && _sending[key] != s) _queued[key] = s;
      return;
    }
    try {
      final raw = box.get(key);
      if (raw == null) return;
      final row = jsonDecode(raw) as Map<String, dynamic>;
      if (row['CodUsuario'] != s.user ||
          key != '${_prefix(s)}${row['CodEmpresa']}/${row['CodSepararEstoque']}' ||
          await scope() != s) {
        throw _blocked();
      }
      if (await check(row, confirmed: row['confirmed'] == true) && await scope() == s) await box.delete(key);
    } finally {
      _busy.remove(key);
    }
  }

  Future<void> run(Map<String, dynamic> row, Future<void> Function() send, void Function(bool valid) finish) async {
    final s = await scope();
    final key = '${_prefix(s)}${row['CodEmpresa']}/${row['CodSepararEstoque']}';
    if (s.user != row['CodUsuario'] || !_busy.add(key)) throw _blocked();
    _sending[key] = s;
    try {
      final box = await _box();
      if (box.containsKey(key)) throw _blocked();
      await box.put(key, jsonEncode(row));
      await box.flush();
      if (await scope() != s) throw _blocked();
      var confirmed = false;
      var rejected = false;
      try {
        await send();
        confirmed = true;
        await box.put(key, jsonEncode({...row, 'confirmed': true}));
      } catch (error) {
        rejected =
            !confirmed &&
            const {
              '50090',
              '50091',
              '50092',
              'INVALID_PAYLOAD',
              'NOT_FOUND',
            }.contains(AppFailure.fromCaught(error).code);
        if (rejected) await box.delete(key);
        rethrow;
      } finally {
        var valid = false;
        try {
          valid = await scope() == s && await check(row, confirmed: confirmed) && await scope() == s;
          if (valid && !rejected) await box.delete(key);
        } catch (error, stack) {
          valid = false;
          AppLogger.warning(
            'Não foi possível validar o carrinho',
            tag: 'PendingCartStore',
            error: error,
            stackTrace: stack,
          );
        }
        finish(valid);
      }
    } finally {
      _sending.remove(key);
      _busy.remove(key);
      final next = _queued.remove(key);
      if (next != null) {
        try {
          if (await scope() == next) await _recover(await _box(), key, next);
        } catch (error, stack) {
          AppLogger.warning(
            'Releitura após troca de conexão pendente',
            tag: 'PendingCartStore',
            error: error,
            stackTrace: stack,
          );
        }
      }
    }
  }
}
