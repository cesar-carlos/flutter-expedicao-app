import 'dart:io';
import 'package:data7_expedicao/data/datasources/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/separation_line_edits.dart';
import 'package:data7_expedicao/domain/services/shortage_deletion.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:data7_expedicao/data/datasources/stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';

class _NoWrites extends Fake implements IStockShortageRepository {}

void main() {
  test('QE persiste antes da emissão e recupera por consulta só no setor e login de origem', () async {
    final directory = await Directory.systemTemp.createTemp('qe_store_');
    Hive.init(directory.path);
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });
    const scope = 'local|3';
    final line = StockShortageLine(1, 2, '00020');
    final request = StockShortageCommand(ShortageDeletion.event, {
      ...line.fields,
      'CodUsuario': 3,
      'CodSetorEstoqueUsuario': 1,
      'Ocorrencia': '54C45076-550C-45D2-9312-66EF9D381CA7',
      'ItemMarca': '00002',
      'CodCarrinho': 8,
      'CodCarrinhoPercurso': 9,
      'ItemCarrinhoPercurso': '00001',
      'VersaoQuebra': '0x0000000000000aAF',
      'CodProduto': 5,
      'CodUnidadeMedida': 'UN',
    }, loginId: 7);
    final inbox = RecoveryInbox();
    var current = true;
    var queries = 0;
    var reviewed = false;
    Future<void> review(StockShortageCommand command, bool background, bool Function() valid) async {
      expect(background, true);
      expect(valid(), true);
      reviewed = true;
    }

    ShortageDeletion service(StockShortagePendingStore store) =>
        ShortageDeletion(store, inbox, SeparationLineEdits(), (row) async {
          expect(row, request.payload);
          queries++;
        }, review);
    final original = StockShortagePendingStore();
    await expectLater(
      service(original).run(
        scope,
        line,
        request,
        () => current,
        send: (mark) async {
          expect((await original.read(scope, line))!.payload, request.payload);
          mark();
          current = false;
          throw StateError('queda');
        },
      ),
      throwsA(isA<StockShortageFailure>()),
    );
    await Hive.close();
    current = true;
    final reopened = StockShortagePendingStore();
    final useCase = StockShortageUseCase(
      store: reopened,
      inbox: inbox,
      repository: _NoWrites(),
      newOperation: () => throw StateError('sem UUID'),
      review: review,
      deletion: service(reopened),
    );
    Future<void> recover({int login = 7, int sector = 1}) =>
        useCase.recover(scope: scope, company: 1, login: login, user: 3, sector: sector, current: () => current);
    await recover(login: 8);
    await recover(sector: 2);
    expect(queries, 0);
    expect(await reopened.hasPending(scope, 1, 2), true);
    final notice = inbox.results.first.timeout(const Duration(seconds: 3));
    await recover();
    expect(queries, 2);
    expect(reviewed, true);
    expect((await notice).outcome, RecoveryOutcome.shortageRemoved);
    expect(await reopened.hasPending(scope, 1, 2), false);
  });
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
