import 'dart:io';

import 'package:data7_expedicao/data/datasources/recovery_inbox.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  test('um aviso corrompido não impede restaurar os demais e permanece para diagnóstico', () async {
    final directory = await Directory.systemTemp.createTemp('inbox-invalid-');
    Hive.init(directory.path);
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });
    final box = await Hive.openBox<String>('se_recovery_notices');
    final prefix = '${Uri.encodeComponent('server|1')}/1/11/';
    await box.put('${prefix}old', '{');
    await box.put('${prefix}bad', '{"CodEmpresa":1,"CodSepararEstoque":20,"Item":"00001","outcome":"novo"}');
    final inbox = RecoveryInbox();
    await inbox.save('server|1', 11, StockShortageLine(1, 20, '00001'), 'ok', RecoveryOutcome.scanApplied);
    final notices = <RecoveryNotice>[];
    final sub = inbox.results.listen(notices.add);
    addTearDown(sub.cancel);
    await inbox.restore('server|1', 1, 11, () => true);
    await Future<void>.delayed(Duration.zero);
    await notices.single.acknowledge();
    expect(box.length, 2);
    expect(box.get('${prefix}old'), '{');
  });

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

      final shortage = outcome.name.startsWith('shortage');
      final pending = await Hive.openBox<String>(shortage ? 'stock_shortage_pending' : 'pending_se_scans');
      final key = shortage ? '${Uri.encodeComponent('server|1')}/1/20/00001' : 'server/1/1/20';
      final raw = '{"${shortage ? 'payload' : 'command'}":{"Operacao":"$uuid"}}';
      await pending.put(key, raw);
      await restore();
      expect(notices, isEmpty);
      await pending.delete(key);
      await restore(login: 12);
      await restore(scope: 'server|2');
      await restore(scope: 'other|1');
      await restore(company: 2);
      expect(notices, isEmpty);
      await restore();
      expect(notices.single.outcome, outcome);
      expect(notices.single.line.key, line.key);
      await pending.put(key, raw);
      await notices.single.acknowledge();
      await pending.delete(key);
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
