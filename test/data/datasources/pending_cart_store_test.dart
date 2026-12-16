import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/data/repositories/cart_cancellation_repository.dart';
import 'package:data7_expedicao/data/repositories/cart_save_repository.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';

class _ReconnectedSocket {
  _ReconnectedSocket(this.id);
  final String id;
  final listeners = <String, Function>{};
  int writes = 0;

  void on(String event, Function callback) => listeners[event] = callback;
  void off(String event) => listeners.remove(event);
  void emit(String event, String payload) {
    writes++;
    throw StateError('Falha durante emissão');
  }
}

void main() {
  late Directory folder;
  late CartScope scope;
  late bool valid;
  late List<bool> checks;
  late int sends;
  const initial = (server: 'https://server:3030', user: 7, generation: 1, session: 'first');
  const row = {'CodEmpresa': 1, 'CodSepararEstoque': 17, 'CodUsuario': 7};
  PendingCartStore open() =>
      PendingCartStore(() async => scope, generation: () => scope.generation, (record, {required confirmed}) async {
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
    for (final sameSession in [false, true]) {
      test('cancel=$cancel protege a pendência conforme tentativa de emissão (mesma sessão=$sameSession)', () async {
        final socket = _ReconnectedSocket(sameSession ? initial.session : 'next');
        final store = open();
        const stage = {
          ...row,
          'CodOrigem': 17,
          'Origem': 'SE',
          'CodCarrinho': 9,
          'CodCarrinhoPercurso': 5,
          'Item': '00001',
          'CodUsuarioInicio': 7,
          'Situacao': 'SEPARANDO',
        };
        final action = cancel
            ? CartCancellationRepository(
                socket: socket,
                pending: store,
                afterCart: (_, _, _) async => false,
              ).cancelCart(
                CartCancellation(
                  ExpeditionCartRouteInternshipConsultationModel.fromJson(stage),
                  7,
                  [],
                  individual: false,
                  physicalScans: [],
                ),
              )
            : CartSaveRepository(
                socket: socket,
                pending: store,
                afterCart: (_, _, _) async => false,
              ).save(ExpeditionCartRouteInternshipModel.fromJson(stage), 7, []);
        if (sameSession) {
          await expectLater(
            action,
            throwsA(
              isA<DataFailure>().having((e) => e.code, 'code', cancel ? 'CANCEL_UNCONFIRMED' : 'SAVE_UNCONFIRMED'),
            ),
          );
          expect(checks, [false]);
          expect(Hive.box<String>('pending_se_carts').length, 1);
        } else {
          await expectLater(action, throwsA(isA<DataFailure>().having((e) => e.code, 'code', 'CART_PENDING')));
          await store.ensureResolved(1, 17);
          expect(checks, isEmpty);
        }
        expect(socket.writes, sameSession ? 1 : 0);
        expect(socket.listeners, isEmpty);
      });
    }

    for (final duringEmit in [false, true]) {
      test('cancel=$cancel remove apenas o registro sem envio (antes do emit=$duringEmit)', () async {
        var reads = 0;
        final store = PendingCartStore(
          () async {
            if (++reads == 2 && !duringEmit) throw StateError('offline');
            return scope;
          },
          (record, {required confirmed}) async => fail('não houve envio'),
          generation: () => scope.generation,
        );
        await expectLater(
          store.run({...row, 'cancel': cancel}, (session, beforeEmit) async {
            expect(session, initial.session);
            scope = (server: initial.server, user: 7, generation: 2, session: 'next');
            beforeEmit();
            sends++;
          }, (_) {}),
          throwsA(isA<DataFailure>()),
        );
        expect(sends, 0);
        expect(reads, 2);
        await Hive.close();
        Hive.init(folder.path);
        await open().ensureResolved(1, 17);
        expect(checks, isEmpty);
      });
    }

    test('cancel=$cancel persiste antes de enviar, reinicia e isola servidor e operador', () async {
      final store = open();
      await store.run({...row, 'cancel': cancel}, (session, beforeEmit) async {
        beforeEmit();
        expect(Hive.box<String>('pending_se_carts').length, 1);
        sends++;
      }, (ok) => expect(ok, isFalse));
      await Hive.close();
      Hive.init(folder.path);
      final restored = open();
      valid = true;
      scope = (server: 'https://other', user: 7, generation: 1, session: 'next');
      await restored.recover();
      scope = (server: initial.server, user: 8, generation: 1, session: 'next');
      await restored.recover();
      expect(checks, [true]);
      scope = (server: initial.server, user: 7, generation: 1, session: 'next');
      await restored.recover();
      await restored.ensureResolved(1, 17);
      expect(checks, [true, true]);
      expect(sends, 1);
      expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
    });
  }

  test('eco durante validação do recibo exige nova leitura sem repetir o envio', () async {
    late PendingCartStore store;
    store = PendingCartStore(() async => scope, generation: () => scope.generation, (
      record, {
      required confirmed,
    }) async {
      checks.add(confirmed);
      if (checks.length == 1) {
        unawaited(store.recoverDocument(1, 17));
        return false;
      }
      return true;
    });
    await store.run(row, (_, beforeEmit) async {
      beforeEmit();
      sends++;
    }, (verified) => expect(verified, isTrue));
    expect(checks, [true, true]);
    expect(sends, 1);
    expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
  });

  test('avisos F7/F8 durante recuperação invalidam a leitura e agrupam nova consulta sem reenvio', () async {
    await open().run(row, (_, beforeEmit) async {
      beforeEmit();
      sends++;
    }, (_) {});
    var reads = 0;
    late PendingCartStore store;
    store = PendingCartStore(() async => scope, generation: () => scope.generation, (
      record, {
      required confirmed,
    }) async {
      if (++reads == 1) {
        await store.recoverDocument(1, 17);
        await store.recoverDocument(1, 17);
        return true;
      }
      return reads > 2;
    });
    await store.recoverDocument(1, 18);
    expect(reads, 0);
    await store.recoverDocument(1, 17);
    expect(reads, 2);
    expect(Hive.box<String>('pending_se_carts').length, 1);
    await store.recoverDocument(1, 17);
    expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
    expect(sends, 1);
  });

  test('reconexões durante a releitura aguardam o fim e usam apenas a sessão mais recente', () async {
    await open().run(row, (session, beforeEmit) async {
      beforeEmit();
      sends++;
    }, (_) {});
    final started = Completer<void>();
    final release = Completer<void>();
    final sessions = <String>[];
    final store = PendingCartStore(() async => scope, generation: () => scope.generation, (
      record, {
      required confirmed,
    }) async {
      sessions.add(scope.session);
      if (sessions.length == 1) {
        started.complete();
        await release.future;
      }
      return true;
    });
    final original = store.recover();
    await started.future;
    for (final session in ['second', 'third']) {
      scope = (server: initial.server, user: 7, generation: 1, session: session);
      await store.recover();
    }
    release.complete();
    await original;
    expect(sessions, ['first', 'third']);
    expect(sends, 1);
    expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
  });

  test('pendência em disco bloqueia edição do mesmo documento até reconciliação', () async {
    final store = open();
    await store.run(row, (session, beforeEmit) async {
      beforeEmit();
      sends++;
    }, (_) {});
    var edits = 0;
    Future<int> edit() async => ++edits;
    await expectLater(store.editItems(1, 17, edit), throwsA(isA<DataFailure>()));
    expect(await store.editItems(1, 18, edit), 1);
    valid = true;
    await store.recover();
    expect(await store.editItems(1, 17, edit), 2);
    expect(sends, 1);
  });

  test('não fecha durante uma alteração física em andamento', () async {
    final store = open();
    final started = Completer<void>();
    final release = Completer<void>();
    final edit = store.editItems(1, 17, () async {
      started.complete();
      await release.future;
    });
    await started.future;
    await expectLater(
      store.run(row, (session, beforeEmit) async {
        beforeEmit();
        sends++;
      }, (_) {}),
      throwsA(isA<DataFailure>()),
    );
    expect(sends, 0);
    release.complete();
    await edit;
    await store.ensureResolved(1, 17);
  });

  test('queda durante envio bloqueia confirmação até releitura sem repetir mutação', () async {
    final store = open();
    await expectLater(
      store.run(row, (session, beforeEmit) async {
        beforeEmit();
        sends++;
        scope = (server: initial.server, user: 7, generation: 1, session: 'next');
        throw TimeoutException('queda');
      }, (ok) => expect(ok, isFalse)),
      throwsA(isA<TimeoutException>()),
    );
    expect(checks, isEmpty);
    await expectLater(store.ensureResolved(1, 17), throwsA(isA<DataFailure>()));
    await expectLater(
      store.run(row, (session, beforeEmit) async {
        beforeEmit();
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
        store.run(row, (session, beforeEmit) async {
          beforeEmit();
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
      store.run(row, (session, beforeEmit) async {
        beforeEmit();
        sends++;
        scope = (server: initial.server, user: 7, generation: 1, session: 'next');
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
    final first = store.run({...row, 'cancel': false}, (session, beforeEmit) async {
      beforeEmit();
      sends++;
      started.complete();
      await release.future;
    }, (_) {});
    await started.future;
    await expectLater(
      store.run({...row, 'cancel': true}, (session, beforeEmit) async {
        beforeEmit();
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
