import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';

class RecoveryBlocks {
  final bool closing;
  final Set<int> carts;
  const RecoveryBlocks(this.closing, this.carts);

  static const _maxId = 2147483647;
  static bool validId(Object? id) => id is int && id > 0 && id <= _maxId;

  factory RecoveryBlocks.parse(Map row, int company, int document) {
    final carts = row['CarrinhosBloqueados'];
    final closing = row['FechamentoBloqueado'];
    if (row.length != 4 ||
        !validId(row['CodEmpresa']) ||
        row['CodEmpresa'] != company ||
        !validId(row['CodSepararEstoque']) ||
        row['CodSepararEstoque'] != document ||
        closing is! bool ||
        carts is! List ||
        (closing && carts.isEmpty)) {
      throw const FormatException('Bloqueios de recuperação divergentes.');
    }
    var previous = 0;
    for (final cart in carts) {
      if (cart is! int || cart <= previous || cart > _maxId) {
        throw const FormatException('Lista de carrinhos bloqueados inválida.');
      }
      previous = cart;
    }
    return RecoveryBlocks(closing, Set<int>.unmodifiable(carts.cast<int>()));
  }
}

class RecoveryGuard {
  RecoveryGuard(this.read, this.stageCart, this.changed);
  final Future<RecoveryBlocks> Function(int, int) read;
  final Future<int> Function(int, int, int, String) stageCart;
  final void Function() changed;

  final _states = <SeparationKey, RecoveryBlocks>{};
  final _requests = <SeparationKey, Object>{};
  final _failed = <SeparationKey>{};
  final _epochs = <SeparationKey, int>{};
  int revision(SeparationKey key) => _epochs[key] ?? 0;
  static const unavailable = 'Confira a conexão e consulte novamente as sobras do F11.';
  static const pending = 'Há sobras do F11 neste carrinho. Conclua a revisão no desktop e consulte novamente.';

  String? message(SeparationKey key, int cart) {
    if (_failed.contains(key)) return unavailable;
    final state = _states[key];
    if (state == null) return 'Consultando sobras do F11…';
    return state.carts.contains(cart) ? pending : null;
  }

  void reset() {
    _requests.clear();
    _states.clear();
    _failed.clear();
    _epochs.clear();
  }

  Future<bool> refresh(SeparationKey key, {bool suspend = false}) async {
    final request = Object();
    _requests[key] = request;
    if (suspend) {
      _epochs[key] = revision(key) + 1;
      _states.remove(key);
      _failed.remove(key);
      changed();
    }
    try {
      final state = await read(key.$1, key.$2);
      if (_requests[key] != request) return false;
      final old = _states[key];
      if (old != null && (state.closing && !old.closing || state.carts.difference(old.carts).isNotEmpty)) {
        _epochs[key] = revision(key) + 1;
      }
      _states[key] = state;
      _failed.remove(key);
      changed();
      return true;
    } catch (_) {
      if (_requests[key] == request) {
        _states.remove(key);
        _failed.add(key);
        _epochs[key] = revision(key) + 1;
        changed();
      }
      return false;
    }
  }

  Future<void> verify(SeparationKey key, String event, Map<String, dynamic> row) async {
    final closing = event == 'separacao.finalizar';
    final scan = event.startsWith('separacao.item.');
    if (!closing && !scan && !event.startsWith('separacao.carrinho.') && !event.startsWith('separacao.falta.')) return;
    if (!await refresh(key)) throw DataFailure(code: 'F11_QUERY', message: unavailable);
    final state = _states[key];
    if (state == null) throw DataFailure(code: 'F11_QUERY', message: unavailable);
    if (closing) {
      if (state.closing) {
        throw DataFailure(
          code: 'F11_PENDING',
          message: 'Conclua a revisão das sobras do F11 no desktop antes de fechar a separação.',
        );
      }
      return;
    }
    if (state.carts.isEmpty) return;
    var cart = row['CodCarrinho'];
    if (scan && event != 'separacao.item.bipar') {
      final route = row['CodCarrinhoPercurso'];
      final item = row['ItemCarrinhoPercurso'];
      if (!RecoveryBlocks.validId(route) || item is! String || !RegExp(r'^\d{5}$').hasMatch(item) || item == '00000') {
        throw DataFailure(code: 'F11_QUERY', message: unavailable);
      }
      cart = await stageCart(key.$1, key.$2, route, item);
    }
    if (!RecoveryBlocks.validId(cart) || !identical(state, _states[key])) {
      throw DataFailure(code: 'F11_QUERY', message: unavailable);
    }
    if (state.carts.contains(cart)) throw DataFailure(code: 'F11_PENDING', message: pending);
  }
}
