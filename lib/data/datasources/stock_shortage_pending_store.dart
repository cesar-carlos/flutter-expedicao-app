import 'dart:convert';

import 'package:hive/hive.dart';

import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';

class StockShortagePendingStore implements IStockShortagePendingStore {
  Future<Box<String>>? _opening;
  Future<Box<String>> _box() async {
    try {
      return await (_opening ??= Hive.openBox<String>('stock_shortage_pending'));
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  String _prefix(String scope, int company, int separation) => '${Uri.encodeComponent(scope)}/$company/$separation/';
  String _key(String scope, StockShortageLine line) => '${_prefix(scope, line.company, line.separation)}${line.item}';

  @override
  Future<List<StockShortageLine>> lines(String scope, int company) async {
    final prefix = '${Uri.encodeComponent(scope)}/$company/';
    final result = <StockShortageLine>[];
    for (final key in (await _box()).keys.whereType<String>().where((k) => k.startsWith(prefix))) {
      final parts = key.substring(prefix.length).split('/');
      if (parts.length != 2 ||
          (int.tryParse(parts.first) ?? 0) <= 0 ||
          !RegExp(r'^(?!00000)\d{5}$').hasMatch(parts.last)) {
        continue;
      }
      result.add(StockShortageLine(company, int.parse(parts.first), parts.last));
    }
    return result;
  }

  @override
  Future<StockShortageCommand?> read(String scope, StockShortageLine line) async {
    final text = (await _box()).get(_key(scope, line));
    if (text == null) return null;
    final raw = jsonDecode(text);
    if (raw is! Map || raw['event'] is! String || raw['payload'] is! Map) {
      throw const StockShortageFailure('Pendência local inválida. Não envie outro lançamento para esta linha.');
    }
    final login = raw['loginId'];
    if (login != null && (login is! int || login <= 0)) {
      throw const StockShortageFailure('Login inválido na pendência de falta. Confira o lançamento original.');
    }
    return StockShortageCommand(
      raw['event'] as String,
      Map<String, dynamic>.from(raw['payload'] as Map),
      loginId: login as int?,
    );
  }

  @override
  Future<void> write(String scope, StockShortageLine line, StockShortageCommand command) async {
    final box = await _box();
    await box.put(
      _key(scope, line),
      jsonEncode({'event': command.event, 'payload': command.payload, 'loginId': ?command.loginId}),
    );
    await box.flush();
  }

  @override
  Future<void> remove(String scope, StockShortageLine line) async => (await _box()).delete(_key(scope, line));

  @override
  Future<bool> hasPending(String scope, int company, int separation) async =>
      (await _box()).keys.any((key) => key is String && key.startsWith(_prefix(scope, company, separation)));
}
