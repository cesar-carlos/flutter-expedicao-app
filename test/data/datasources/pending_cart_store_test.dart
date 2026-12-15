import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/core/results/index.dart';

void main() {
  late Directory folder;
  late CartScope scope;
  late bool valid;
  late List<bool> checks;
  late int sends;
  const initial = (server: 'https://server:3030', user: 7, session: 'first');
  const row = {'CodEmpresa': 1, 'CodSepararEstoque': 17, 'CodUsuario': 7};
  PendingCartStore open() => PendingCartStore(() async => scope, (record, {required confirmed}) async {
    checks.add(confirmed);
    return valid;
  });
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('exp_cart_test_');
    Hive.init(folder.path);
    scope = initial;
    valid = false;
    checks = [];
    sends = 0;
  });
  tearDown(() async {
    await Hive.close();
    await folder.delete(recursive: true);
  });

  for (final cancel in [false, true]) {
    test('cancel=$cancel persiste antes de enviar, reinicia e isola servidor e operador', () async {
      final store = open();
      await store.run({...row, 'cancel': cancel}, () async {
        expect(Hive.box<String>('pending_se_carts').length, 1);
        sends++;
      }, (ok) => expect(ok, isFalse));
      await Hive.close();
      Hive.init(folder.path);
      final restored = open();
      valid = true;
      scope = (server: 'https://other', user: 7, session: 'next');
      await restored.recover();
      scope = (server: initial.server, user: 8, session: 'next');
      await restored.recover();
      expect(checks, [true]);
      scope = (server: initial.server, user: 7, session: 'next');
      await restored.recover();
      await restored.ensureResolved(1, 17);
      expect(checks, [true, true]);
      expect(sends, 1);
      expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
    });
  }

  test('queda durante envio bloqueia confirmação até releitura sem repetir mutação', () async {
    final store = open();
    await expectLater(
      store.run(row, () async {
        sends++;
        scope = (server: initial.server, user: 7, session: 'next');
        throw TimeoutException('queda');
      }, (ok) => expect(ok, isFalse)),
      throwsA(isA<TimeoutException>()),
    );
    expect(checks, isEmpty);
    await expectLater(store.ensureResolved(1, 17), throwsA(isA<DataFailure>()));
    await expectLater(
      store.run(row, () async {
        sends++;
      }, (_) {}),
      throwsA(isA<DataFailure>()),
    );
    valid = true;
    await expectLater(store.ensureResolved(1, 17), throwsA(isA<DataFailure>()));
    await store.ensureResolved(1, 17);
    expect(checks, [false, false]);
    expect(sends, 1);
  });

  for (final code in ['50090', '50091', '50092']) {
    test('rejeição definitiva $code com foto divergente não retém pendência', () async {
      final store = open();
      await expectLater(
        store.run(row, () async {
          sends++;
          throw DataFailure(message: 'Rejeitado', code: code);
        }, (_) {}),
        throwsA(isA<DataFailure>()),
      );
      await store.ensureResolved(1, 17);
      expect(checks, [false]);
      expect(sends, 1);
    });
  }
  test('reconexão antes do timeout agenda releitura sem reenviar', () async {
    final store = open();
    valid = true;
    await expectLater(
      store.run(row, () async {
        sends++;
        scope = (server: initial.server, user: 7, session: 'next');
        await store.recover();
        expect(checks, isEmpty);
        throw TimeoutException('queda');
      }, (ok) => expect(ok, isFalse)),
      throwsA(isA<TimeoutException>()),
    );
    expect(checks, [false]);
    expect(sends, 1);
    await store.ensureResolved(1, 17);
  });
  test('salvamento e cancelamento simultâneos usam a mesma trava do documento', () async {
    final store = open();
    final started = Completer<void>();
    final release = Completer<void>();
    final first = store.run({...row, 'cancel': false}, () async {
      sends++;
      started.complete();
      await release.future;
    }, (_) {});
    await started.future;
    await expectLater(
      store.run({...row, 'cancel': true}, () async {
        sends++;
      }, (_) {}),
      throwsA(isA<DataFailure>()),
    );
    await store.recover();
    expect(checks, isEmpty);
    release.complete();
    await first;
    expect(sends, 1);
  });
}
