import 'dart:io';

import 'package:data7_expedicao/data/datasources/recovery_inbox.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  for (final outcome in RecoveryOutcome.values) {
    test('aviso ${outcome.name} sobrevive até ciência pelo login original', () async {
      final directory = await Directory.systemTemp.createTemp('review-inbox-');
      Hive.init(directory.path);
      addTearDown(() async {
        await Hive.close();
        await directory.delete(recursive: true);
      });
      const uuid = '20000000-0000-4000-8000-000000000001';
      final first = RecoveryInbox();
      final line = StockShortageLine(1, 20, '00001');
      await first.save('server|1', 11, line, uuid, outcome);
      await first.save('server|1', 11, line, uuid.toUpperCase(), outcome);
      await Hive.close();
      final inbox = RecoveryInbox();
      final notices = <RecoveryNotice>[];
      final sub = inbox.results.listen(notices.add);
      addTearDown(sub.cancel);
      var generation = 1;
      Future<void> restore({String scope = 'server|1', int company = 1, int login = 11}) async {
        final initial = generation;
        await inbox.restore(scope, company, login, () => initial == generation);
        await Future<void>.delayed(Duration.zero);
      }

      await restore(login: 12);
      await restore(scope: 'server|2');
      await restore(scope: 'other|1');
      await restore(company: 2);
      expect(notices, isEmpty);
      await restore();
      expect(notices.single.outcome, outcome);
      expect(notices.single.line.key, line.key);
      generation++;
      expect(notices.single.current(), isFalse);
      await notices.single.acknowledge();
      await restore();
      expect(notices, hasLength(2));
      await notices.last.acknowledge();
      await Hive.close();
      await restore();
      expect(notices, hasLength(2));
    });
  }
}
