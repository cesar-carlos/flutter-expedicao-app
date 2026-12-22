import 'package:data7_expedicao/core/utils/app_logger.dart';

/// Uma leitura antiga não pode substituir uma edição ou limpeza mais recente.
class PersistedFilters<T> {
  PersistedFilters({required T empty, required this.read, required this.write, required this.remove})
    : _empty = empty,
      _current = empty;

  final T _empty;
  final Future<T> Function() read;
  final Future<void> Function(T) write;
  final Future<void> Function() remove;
  T _current;
  T get current => _current;
  int _revision = 0;
  Future<void>? _pending;

  Future<void> restore() async {
    final revision = ++_revision;
    if (_pending != null) return;
    try {
      final saved = await read();
      if (revision == _revision) _current = saved;
    } catch (error, stack) {
      AppLogger.warning('Falha ao restaurar filtros de $T', tag: 'PersistedFilters', error: error, stackTrace: stack);
    }
  }

  Future<void> apply(T filters) => _change(filters, () => write(filters));
  Future<void> clear() => _change(_empty, remove);

  Future<void> _change(T next, Future<void> Function() action) {
    _revision++;
    _current = next;
    // Serializa a persistência sem atrasar a atualização local.
    final operation = _persist(_pending, action);
    _pending = operation;
    return operation.whenComplete(() {
      if (identical(_pending, operation)) _pending = null;
    });
  }

  Future<void> _persist(Future<void>? previous, Future<void> Function() action) async {
    try {
      if (previous != null) await previous;
      await action();
    } catch (error, stack) {
      AppLogger.warning('Falha ao persistir filtros de $T', tag: 'PersistedFilters', error: error, stackTrace: stack);
    }
  }
}
