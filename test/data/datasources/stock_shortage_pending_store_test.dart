import 'dart:io';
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
      });
      await StockShortagePendingStore().write('server|1', line, command);
      await Hive.close();
      final reopened = StockShortagePendingStore();
      expect((await reopened.read('server|1', line))!.payload, command.payload);
      expect(await reopened.read('server|2', line), isNull);
      expect(await reopened.read('other-server|1', line), isNull);
      expect(await reopened.hasPending('server|1', 1, 20), isTrue);
      await reopened.remove('server|1', line);
      expect(await reopened.hasPending('server|1', 1, 20), isFalse);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });
}
