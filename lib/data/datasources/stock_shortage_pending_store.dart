import 'dart:convert';

import 'package:crypto/crypto.dart';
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

  String _checksum(String key, Map record) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            key,
            {...record}..remove('checksum'),
          ]),
        ),
      )
      .toString();

  @override
  Future<StockShortageCommand?> read(String scope, StockShortageLine line) async {
    final text = (await _box()).get(_key(scope, line));
    if (text == null) return null;
    final raw = jsonDecode(text);
    if (raw is! Map || raw['event'] is! String || raw['payload'] is! Map) {
      throw const StockShortageFailure('Pendência local inválida. Não envie outro lançamento para esta linha.');
    }
    final legacy = !raw.containsKey('version') && !raw.containsKey('checksum');
    if (!legacy && (raw['version'] != 51 || raw['checksum'] != _checksum(_key(scope, line), raw))) {
      throw const StockShortageFailure('Integridade da pendência F9 divergente. Confira a operação original.');
    }
    final login = raw['loginId'];
    if (login != null && (login is! int || login <= 0)) {
      throw const StockShortageFailure('Login inválido na pendência de falta. Confira o lançamento original.');
    }
    final decision = raw['decision'];
    if (raw.containsKey('decision') &&
        (decision is! Map ||
            decision['Aplicada'] is! bool ||
            decision['Operacao'] is! String ||
            decision['Operacao'] != raw['payload']['Operacao'] ||
            decision['event'] != raw['event'] ||
            line.fields.entries.any((e) => decision[e.key] != e.value))) {
      throw const StockShortageFailure('Decisão de falta divergente. Confira a pendência original.');
    }
    return StockShortageCommand(
      raw['event'] as String,
      Map<String, dynamic>.from(raw['payload'] as Map),
      loginId: login as int?,
      applied: legacy ? null : decision?['Aplicada'] as bool?,
    );
  }

  @override
  Future<void> write(String scope, StockShortageLine line, StockShortageCommand command) async {
    final box = await _box();
    final key = _key(scope, line);
    final record = <String, dynamic>{
      'version': 51,
      'event': command.event,
      'payload': command.payload,
      'loginId': ?command.loginId,
      if (command.applied != null)
        'decision': {
          ...line.fields,
          'event': command.event,
          'Operacao': command.payload['Operacao'],
          'Aplicada': command.applied,
        },
    };
    record['checksum'] = _checksum(key, record);
    await box.put(key, jsonEncode(record));
    await box.flush();
  }

  @override
  Future<void> remove(String scope, StockShortageLine line) async => (await _box()).delete(_key(scope, line));

  @override
  Future<bool> hasPending(String scope, int company, int separation) async =>
      (await _box()).keys.any((key) => key is String && key.startsWith(_prefix(scope, company, separation)));
}
