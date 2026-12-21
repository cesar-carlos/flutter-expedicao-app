import 'package:data7_expedicao/domain/models/stock_shortage.dart';

/// Bipagens compartilham a fila do documento. O F9 exige exclusividade na linha.
class SeparationLineEdits {
  final _owners = <(int, int, String), int>{};

  void Function() acquire(int company, int document, String item, {required bool shortage}) {
    final key = (company, document, item);
    final count = _owners[key] ?? 0;
    if (count < 0 || (shortage && count > 0)) {
      throw const StockShortageFailure('Aguarde a bipagem ou o F9 desta linha terminar.', code: 'LINE_BUSY');
    }
    _owners[key] = shortage ? -1 : count + 1;
    return () {
      final remaining = _owners[key]! - 1;
      if (remaining > 0) {
        _owners[key] = remaining;
      } else {
        _owners.remove(key);
      }
    };
  }
}
