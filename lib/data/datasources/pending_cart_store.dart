import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'dart:convert';
import 'package:data7_expedicao/core/errors/app_error.dart';

import 'package:hive/hive.dart';

import 'package:data7_expedicao/data/repositories/cart_operation.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/results/index.dart';

typedef CartScope = ({String server, int user, String session, int generation});
typedef PendingCheck = Future<bool> Function(Map<String, dynamic> record, {required bool confirmed});

enum _Review { valid, pending, cancelledByErp }

/// Uma pendência por documento e operador. Nunca guarda uma função de reenvio.
class PendingCartStore {
  PendingCartStore(
    this.scope,
    this.check, {
    required this.generation,
    this.resolve,
    this.beginEdit,
    this.acceptsCompany,
    this.cancelledByErp,
  });
  final Future<bool> Function(Map<String, dynamic>, String)? resolve;
  final EditPermission? beginEdit;
  final int Function() generation;
  final bool Function(int)? acceptsCompany;
  final PendingCheck? cancelledByErp;
  bool _allowed(int company) => acceptsCompany?.call(company) ?? true;
  final Future<CartScope> Function() scope;
  final PendingCheck check;
  final _edits = <String, int>{};
  final _running = <String, CartScope>{};
  final _runningCarts = <String, int>{};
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
    if (_running.containsKey(key) || _edits.containsKey(key)) throw _blocked();
    if (box.containsKey(key)) {
      await _recover(box, key, s);
      // A tela ainda contém os dados anteriores à releitura.
      throw _blocked();
    }
  }

  /// Retorna true apenas quando não resta pendência no mesmo escopo.
  Future<bool> recoverDocument(int company, int document) async {
    final initial = generation();
    // Marque a consulta em curso antes de aguardar a sessão. A liberação
    // confere o escopo completo antes de fazer a próxima leitura.
    for (final entry in _running.entries) {
      final active = entry.value;
      if (active.generation == initial && entry.key == '${_prefix(active)}$company/$document') {
        _queued[entry.key] = active;
        return false;
      }
    }
    final s = await scope();
    final key = '${_prefix(s)}$company/$document';
    final box = await _box();
    if (s.generation != initial || generation() != initial) return false;
    if (!box.containsKey(key)) return true;
    if (_running.containsKey(key)) {
      _queued[key] = s;
      return false;
    }
    await _recover(box, key, s);
    return generation() == initial && await scope() == s && !box.containsKey(key);
  }

  Future<void> recoverCarts(int company, Set<int> carts) async {
    // Invalida todas as revisões afetadas antes da primeira espera, inclusive na reconexão.
    final initial = generation();
    final marked = <String>{};
    for (final entry in _running.entries) {
      final active = entry.value;
      if (active.generation == initial &&
          entry.key.startsWith('${_prefix(active)}$company/') &&
          carts.contains(_runningCarts[entry.key])) {
        _queued[entry.key] = active;
        marked.add(entry.key);
      }
    }
    final s = await scope();
    if (s.generation != initial) return;
    final box = await _box();
    final prefix = '${_prefix(s)}$company/';
    for (final key in box.keys.whereType<String>().where((k) => k.startsWith(prefix)).toList()) {
      if (marked.contains(key)) continue;
      if (await scope() != s) return;
      final raw = box.get(key);
      if (raw == null) continue;
      try {
        final row = jsonDecode(raw) as Map<String, dynamic>;
        if (!carts.contains(row['CodCarrinho'])) continue;
        if (_running.containsKey(key)) {
          _queued[key] = s;
        } else {
          await _recover(box, key, s);
        }
      } catch (error, stack) {
        AppLogger.warning(
          'Pendência mantida após agrupamento',
          tag: 'PendingCartStore',
          error: error,
          stackTrace: stack,
        );
      }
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

  // Uma nova queda entre o resolver e a revisão não deve perder a decisão.
  // Vincule-a à ação, à versão e à identidade completa da tentativa.
  Future<bool> _resolveOnce(Box<String> box, String key, CartScope s, Map<String, dynamic> row) async {
    final identity = {...cartOperationIdentity(row), 'cancel': row['cancel'], 'VersaoEdicao': row['VersaoEdicao']};
    final raw = box.get(key);
    if (raw == null) throw _blocked();
    final stored = jsonDecode(raw) as Map<String, dynamic>;
    if (!matchesCartReceipt({for (final field in identity.keys) field: stored[field]}, identity) ||
        stored.containsKey('confirmed')) {
      throw _blocked();
    }
    if (stored.containsKey('resolution')) {
      final decision = stored['resolution'];
      if (decision is! Map<String, dynamic>) throw _blocked();
      final applied = decision['Aplicada'];
      if (applied is! bool || !matchesCartReceipt(decision, {...identity, 'Aplicada': applied})) throw _blocked();
      return applied;
    }
    final decide = resolve;
    if (decide == null) throw _blocked();
    final applied = await decide(row, s.session);
    if (await scope() != s || !_allowed(row['CodEmpresa'] as int) || box.get(key) != raw) throw _blocked();
    stored['resolution'] = {...identity, 'Aplicada': applied};
    await box.put(key, jsonEncode(stored));
    await box.flush();
    return applied;
  }

  Future<_Review> _review(
    Box<String> box,
    String key,
    Map<String, dynamic> row,
    CartScope s,
    bool confirmed, {
    void Function(bool)? onDecision,
  }) async {
    final company = row['CodEmpresa'] as int;
    if (await scope() != s || !_allowed(company)) return _Review.pending;
    if (!row.containsKey('Operacao')) {
      if (row.containsKey('resolution')) throw _blocked();
      return await check(row, confirmed: confirmed) ? _Review.valid : _Review.pending;
    }
    if (confirmed) {
      cartOperationIdentity(row);
      if (row.containsKey('resolution')) throw _blocked();
    } else {
      final applied = await _resolveOnce(box, key, s, row);
      if (await scope() != s || !_allowed(company)) return _Review.pending;
      onDecision?.call(applied);
      row = {...row, 'Aplicada': applied};
      confirmed = applied;
    }
    final terminal = cancelledByErp;
    if (terminal == null) return await check(row, confirmed: confirmed) ? _Review.valid : _Review.pending;
    // Se a edição já desapareceu, a revisão normal pode falhar até na leitura da versão.
    try {
      if (await check(row, confirmed: confirmed)) return _Review.valid;
    } catch (error, stack) {
      AppLogger.warning(
        'Revisão incompleta. Verificando cancelamento do documento',
        tag: 'PendingCartStore',
        error: error,
        stackTrace: stack,
      );
    }
    final raw = box.get(key);
    bool current() => _allowed(company) && !_queued.containsKey(key) && raw != null && box.get(key) == raw;
    if (await scope() != s || !current()) return _Review.pending;
    if (!await terminal(row, confirmed: confirmed) || await scope() != s || !current()) return _Review.pending;
    // Preserva a foto e a decisão sem converter o cancelamento em sucesso do comando.
    final history = await Hive.openBox<String>('archived_se_carts');
    if (await scope() != s || !current()) return _Review.pending;
    await history.put(
      '$key/${row['Operacao']}',
      jsonEncode({...row, 'Aplicada': confirmed, 'SituacaoDocumento': 'CANCELADA'}),
    );
    await history.flush();
    if (await scope() == s && current()) await box.delete(key);
    return _Review.cancelledByErp;
  }

  Future<void> _recover(Box<String> box, String key, CartScope s) async {
    if (_running.containsKey(key)) {
      if (_running[key] != s) _queued[key] = s;
      return;
    }
    _running[key] = s;
    try {
      final raw = box.get(key);
      if (raw == null) return;
      final row = jsonDecode(raw) as Map<String, dynamic>;
      if (row['CodCarrinho'] is int) _runningCarts[key] = row['CodCarrinho'];
      if (!_allowed(row['CodEmpresa'] as int)) return;
      if (row['CodUsuario'] != s.user ||
          key != '${_prefix(s)}${row['CodEmpresa']}/${row['CodSepararEstoque']}' ||
          await scope() != s) {
        throw _blocked();
      }
      if (await _review(box, key, row, s, row['confirmed'] == true) == _Review.valid &&
          await scope() == s &&
          _allowed(row['CodEmpresa'] as int) &&
          !_queued.containsKey(key)) {
        await box.delete(key);
      }
    } finally {
      await _release(key);
    }
  }

  // Leituras físicas podem ocorrer em paralelo. O fechamento exige exclusividade.
  Future<T> editItems<T>(int company, int document, Future<T> Function() edit) async {
    final s = await scope();
    final key = '${_prefix(s)}$company/$document';
    final box = await _box();
    if (_running.containsKey(key) || box.containsKey(key)) throw _blocked();
    _edits[key] = (_edits[key] ?? 0) + 1;
    try {
      if (await scope() != s || !_allowed(company)) throw _blocked();
      return await edit();
    } finally {
      final remaining = _edits[key]! - 1;
      if (remaining == 0) {
        _edits.remove(key);
      } else {
        _edits[key] = remaining;
      }
    }
  }

  Future<void> run(
    Map<String, dynamic> row,
    Future<void> Function(String session, void Function() beforeEmit) send,
    void Function(bool valid) finish,
  ) async {
    final initial = generation();
    final allowed = beginEdit?.call(row['CodEmpresa'] as int, row['CodSepararEstoque'] as int);
    final s = await scope();
    if (initial != s.generation || allowed?.call() == false) throw _blocked();
    final key = '${_prefix(s)}${row['CodEmpresa']}/${row['CodSepararEstoque']}';
    if (!_allowed(row['CodEmpresa'] as int) ||
        s.user != row['CodUsuario'] ||
        _running.containsKey(key) ||
        _edits.containsKey(key)) {
      throw _blocked();
    }
    _running[key] = s;
    if (row['CodCarrinho'] is int) _runningCarts[key] = row['CodCarrinho'];
    try {
      final box = await _box();
      if (box.containsKey(key)) throw _blocked();
      var emitting = false;
      var confirmed = false;
      var rejected = false;
      var applied = false;
      var archived = false;
      Object? sendError;
      StackTrace? sendStack;
      try {
        await box.put(key, jsonEncode(row));
        await box.flush();
        if (await scope() != s) throw _blocked();
        await send(s.session, () {
          if (generation() != initial || allowed?.call() == false) throw _blocked();
          emitting = true;
        });
        confirmed = true;
        await box.put(key, jsonEncode({...row, 'confirmed': true}));
        await box.flush();
      } catch (error, stack) {
        if (!emitting) {
          // Nenhuma tentativa chegou ao emit. A chave segue sob nossa trava.
          await box.delete(key);
          throw DataFailure(
            code: 'CART_PENDING',
            message: error is DataError && error.code == 'CART_TOO_LARGE'
                ? error.message
                : error is DataFailure && const {'F11_QUERY', 'F11_PENDING'}.contains(error.code)
                ? error.message
                : 'Comando não enviado. Recarregue o carrinho e confirme novamente.',
            exception: error,
          );
        }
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
        sendError = error;
        sendStack = stack;
      } finally {
        var valid = false;
        try {
          // A leitura a seguir já cobre avisos recebidos antes da resposta.
          if (_queued[key] == s) _queued.remove(key);
          Future<bool> verify() async {
            if (!emitting || archived || (rejected && row.containsKey('Operacao'))) return false;
            final result = await _review(box, key, row, s, confirmed, onDecision: (decision) => applied = decision);
            archived = result == _Review.cancelledByErp;
            return result == _Review.valid && await scope() == s && _allowed(row['CodEmpresa'] as int);
          }

          valid = await verify();
          // O eco do próprio commit pode chegar durante a validação da resposta.
          if (_queued[key] == s) {
            _queued.remove(key);
            valid = await verify();
          }
          if (_queued.containsKey(key)) valid = false;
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
        // A confirmação do UUID e a releitura integral substituem a resposta perdida.
        if (valid && applied) sendError = null;
      }
      if (archived) {
        throw DataFailure(code: 'CART_PENDING', message: 'Separação cancelada pelo ERP. Não repita a operação.');
      }
      if (sendError != null) Error.throwWithStackTrace(sendError, sendStack!);
    } finally {
      await _release(key);
    }
  }

  Future<void> _release(String key) async {
    _running.remove(key);
    _runningCarts.remove(key);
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
