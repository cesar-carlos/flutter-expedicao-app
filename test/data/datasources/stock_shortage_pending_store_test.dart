import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:data7_expedicao/data/datasources/stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';

void main() {
  test('should recover original command after reopening and isolate server and user', () async {
    final directory = await Directory.systemTemp.createTemp('shortage_test_');
    Hive.init(directory.path);
    try {
      final line = StockShortageLine(1, 20, '00001');
      final command = StockShortageCommand('separacao.falta.registro', {
        'Operacao': 'original',
        'Total': '2.5000',
        'SessionId': 'old-session',
      }, loginId: 42);
      await StockShortagePendingStore().write('server|1', line, command.decided(false));
      await Hive.close();
      final reopened = StockShortagePendingStore();
      final stored = (await reopened.read('server|1', line))!;
      expect(stored.payload, command.payload);
      expect(stored.loginId, 42);
      expect(stored.applied, isFalse);
      expect(stored.payload.containsKey('Aplicada'), isFalse);
      expect((await reopened.lines('server|1', 1)).single.key, line.key);
      expect(await reopened.lines('server|1', 2), isEmpty);
      expect(await reopened.lines('server|2', 1), isEmpty);
      expect(stored.payload.containsKey('loginId'), isFalse);
      expect(await reopened.read('server|2', line), isNull);
      expect(await reopened.read('other-server|1', line), isNull);
      expect(await reopened.hasPending('server|1', 1, 20), isTrue);
      final box = Hive.box<String>('stock_shortage_pending');
      final record = jsonDecode(box.values.single);
      for (final change in ['Total', 'SessionId', 'Aplicada', 'loginId']) {
        final copy = jsonDecode(jsonEncode(record));
        if (change == 'Aplicada') {
          copy['decision'][change] = true;
        } else if (change == 'loginId') {
          copy[change] = 43;
        } else {
          copy['payload'][change] = 'alterado';
        }
        await box.put(box.keys.single, jsonEncode(copy));
        await expectLater(reopened.read('server|1', line), throwsA(isA<StockShortageFailure>()));
      }
      final legacy = {...record as Map}
        ..remove('version')
        ..remove('checksum');
      await box.put(box.keys.single, jsonEncode(legacy));
      expect((await reopened.read('server|1', line))!.applied, isNull);
      record['decision']['Operacao'] = 'outro';
      await box.put(box.keys.single, jsonEncode(record));
      await expectLater(reopened.read('server|1', line), throwsA(isA<StockShortageFailure>()));
      expect(await reopened.hasPending('server|1', 1, 20), isTrue);
      await reopened.remove('server|1', line);
      expect(await reopened.hasPending('server|1', 1, 20), isFalse);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });
}
