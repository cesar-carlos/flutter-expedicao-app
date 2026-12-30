import 'dart:async';
import 'dart:convert';
import 'package:data7_expedicao/data/repositories/cart_operation.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/data/repositories/cart_cancellation_repository.dart';
import 'package:data7_expedicao/data/repositories/cart_save_repository.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import '../../support/socket_response.dart';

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

class _ResolverSocket extends _ReconnectedSocket {
  _ResolverSocket(super.id);
  final events = <String>[];
  final commands = <Map<String, dynamic>>[];
  Map<String, dynamic> result = {};
  String? foreignField;
  bool missing = false;

  @override
  void emit(String event, String payload) {
    final request = jsonDecode(payload);
    final row = request['Mutation'].single as Map<String, dynamic>;
    events.add(event);
    commands.add(row);
    final field = foreignField;
    if (field != null) {
      final other = responseIdentifiers(request);
      if (missing) {
        other.remove(field);
      } else {
        other[field] = 'outro';
      }
      final reply = listeners[request['ResponseIn']]!;
      if (!event.endsWith('.resolver')) {
        reply({
          ...other,
          'Error': ['[50092] Recusa de outro pedido'],
        });
        return;
      }
      reply(
        jsonEncode({
          ...other,
          'Mutation': [
            {...row, 'Aplicada': true},
          ],
        }),
      );
    }
    if (!event.endsWith('.resolver')) {
      final stored = jsonDecode(Hive.box<String>('pending_se_carts').values.single);
      expect(stored['Operacao'], row['Operacao']);
      expect(stored['VersaoEdicao'], row['VersaoEdicao']);
      throw StateError('Resposta perdida');
    }
    expect(request['Session'], id);
    expect(
      row.keys,
      unorderedEquals([
        'CodEmpresa',
        'CodSepararEstoque',
        'CodCarrinhoPercurso',
        'CodCarrinho',
        'ItemCarrinhoPercurso',
        'CodUsuario',
        'Operacao',
      ]),
    );
    listeners[request['ResponseIn']]!(
      jsonEncode({
        ...responseIdentifiers(request),
        'Mutation': [
          {...row, 'Operacao': row['Operacao'].toString().toUpperCase(), ...result},
        ],
      }),
    );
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

  test('confirmação persistida exige identidade válida e não repete o resolver após cancelamento ERP', () async {
    final box = await Hive.openBox<String>('pending_se_carts');
    final key = '${Uri.encodeComponent(scope.server)}/7/1/17';
    final snapshot = {
      ...row,
      'confirmed': true,
      'CodCarrinho': 9,
      'CodCarrinhoPercurso': 5,
      'ItemCarrinhoPercurso': '00001',
      'cancel': false,
      'VersaoEdicao': 'A' * 64,
      'Operacao': 'inválida',
    };
    var decisions = 0;
    final store = PendingCartStore(
      () async => scope,
      (record, {required confirmed}) async => false,
      generation: () => scope.generation,
      resolve: (record, session) async {
        decisions++;
        return true;
      },
      cancelledByErp: (row, {required confirmed}) async => confirmed,
    );
    await box.put(key, jsonEncode(snapshot));
    await store.recover();
    expect(box.containsKey(key), isTrue);
    await box.put(key, jsonEncode({...snapshot, 'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5'}));
    await store.recover();
    expect(box.isEmpty, isTrue);
    expect(decisions, 0);
    expect(jsonDecode(Hive.box<String>('archived_se_carts').values.single)['Aplicada'], isTrue);
  });

  test('aviso de agrupamento invalida a revisão da reconexão antes de aguardar a sessão', () async {
    final waiting = Completer<CartScope>();
    final reading = Completer<void>();
    final release = Completer<void>();
    var delayScope = false;
    final store = PendingCartStore(
      () => delayScope ? waiting.future : Future.value(scope),
      generation: () => scope.generation,
      (record, {required confirmed}) async {
        checks.add(confirmed);
        if (checks.length == 2) {
          reading.complete();
          await release.future;
          return true;
        }
        return false;
      },
    );
    await store.run(
      {
        ...row,
        'CodCarrinho': 5,
        'CodCarrinhoPercurso': 1,
        'ItemCarrinhoPercurso': '00001',
        'cancel': false,
        'VersaoEdicao': 'A' * 64,
        'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
      },
      (_, emit) async {
        emit();
        sends++;
      },
      (_) {},
    );
    scope = (server: initial.server, user: 7, generation: 2, session: 'new');
    final recovery = store.recover();
    await reading.future;
    delayScope = true;
    final notice = store.recoverCarts(1, {5, 6});
    delayScope = false;
    release.complete();
    await recovery;
    expect(Hive.box<String>('pending_se_carts').length, 1);
    expect(checks, [true, true, true]);
    waiting.complete(scope);
    await notice;
    expect(sends, 1);
    expect(checks.length, 3);
  });

  test('agrupamento só revisa pendências dos carrinhos e empresa afetados', () async {
    final store = open();
    for (final cart in [5, 6, 7]) {
      await store.run({...row, 'CodCarrinho': cart, 'CodSepararEstoque': 10 + cart}, (_, emit) async {
        emit();
        sends++;
      }, (_) {});
    }
    valid = true;
    checks.clear();
    await store.recoverCarts(2, {5, 6, 7});
    expect(checks, isEmpty);
    await store.recoverCarts(1, {5, 6});
    expect(checks, [true, true]);
    expect(sends, 3);
    final remaining = Hive.box<String>('pending_se_carts').values.single;
    expect(jsonDecode(remaining)['CodCarrinho'], 7);
  });

  for (final cancel in [false, true]) {
    for (final field in ['Session', 'ResponseIn']) {
      for (final missing in [true, false]) {
        test(
          'should keep UUID after foreign 50092 and ignore unrelated resolution cancel=$cancel $field missing=$missing',
          () async {
            final socket = _ResolverSocket(scope.session)
              ..foreignField = field
              ..missing = missing
              ..result = {'Aplicada': false};
            final pending = {
              ...row,
              'cancel': cancel,
              'CodCarrinho': 9,
              'CodCarrinhoPercurso': 5,
              'ItemCarrinhoPercurso': '00001',
              'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
              'VersaoEdicao': 'A' * 64,
              'items': [],
            };
            final action = cancel ? 'cancelar' : 'salvar';
            final store = PendingCartStore(
              () async => scope,
              generation: () => scope.generation,
              resolve: (record, session) => resolveCartOperation(record, session, socket: socket),
              (record, {required confirmed}) async {
                checks.add(confirmed);
                return valid;
              },
            );
            await expectLater(
              store.run(pending, (session, beforeEmit) async {
                await SocketRequestHelper.mutation(
                  baseEvent: 'separacao.carrinho.$action',
                  entityJson: cartOperationIdentity(pending),
                  singleElementList: true,
                  expectedSession: session,
                  socket: socket,
                  beforeEmit: beforeEmit,
                  timeout: const Duration(milliseconds: 50),
                  fromJson: (value) => value,
                );
              }, (ok) => expect(ok, isFalse)),
              throwsA(isA<DataError>().having((e) => e.message, 'timeout', contains('Tempo limite'))),
            );
            final box = Hive.box<String>('pending_se_carts');
            final saved = jsonDecode(box.values.single);
            expect(saved['Operacao'], pending['Operacao']);
            expect(saved['resolution']['Aplicada'], isFalse);
            expect(checks, [false]);
            valid = true;
            expect(await store.recoverDocument(1, 17), isTrue);
            expect(checks, [false, false]);
            expect(socket.events, ['first separacao.carrinho.$action', 'first separacao.carrinho.$action.resolver']);
            expect(socket.listeners, isEmpty);
            expect(box.isEmpty, isTrue);
          },
        );
      }
    }

    test('cancelamento ERP após recibo não anuncia sucesso no coletor cancel=$cancel', () async {
      final store = PendingCartStore(
        () async => scope,
        (record, {required confirmed}) async {
          expect(confirmed, isTrue);
          return false;
        },
        generation: () => scope.generation,
        cancelledByErp: (row, {required confirmed}) async => confirmed && row['cancel'] == cancel,
      );
      await expectLater(
        store.run(
          {
            ...row,
            'cancel': cancel,
            'CodCarrinho': 9,
            'CodCarrinhoPercurso': 5,
            'ItemCarrinhoPercurso': '00001',
            'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
            'VersaoEdicao': 'A' * 64,
            'items': [],
          },
          (session, emit) async {
            emit();
            sends++;
          },
          checks.add,
        ),
        throwsA(
          isA<DataFailure>()
              .having((e) => e.code, 'code', 'CART_PENDING')
              .having((e) => e.message, 'message', contains('cancelada pelo ERP')),
        ),
      );
      expect(checks, [false]);
      expect(sends, 1);
      expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
      final archived = jsonDecode(Hive.box<String>('archived_se_carts').values.single);
      expect(archived['Aplicada'], isTrue);
      expect(archived['SituacaoDocumento'], 'CANCELADA');
    });

    for (final applied in [true, false]) {
      test('resposta perdida só confirma UUID aplicado e validado cancel=$cancel applied=$applied', () async {
        final socket = _ResolverSocket(scope.session)..result = {'Aplicada': applied};
        final store = PendingCartStore(
          () async => scope,
          generation: () => scope.generation,
          resolve: (record, session) => resolveCartOperation(record, session, socket: socket),
          (record, {required confirmed}) async {
            checks.add(confirmed);
            return valid;
          },
        );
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
        Future<void> submit() => cancel
            ? CartCancellationRepository(socket: socket, pending: store, afterCart: (_, _, _) async => true).cancelCart(
                CartCancellation(
                  ExpeditionCartRouteInternshipConsultationModel.fromJson(stage),
                  7,
                  [],
                  individual: false,
                  physicalScans: [],
                  version: 'A' * 64,
                ),
              )
            : CartSaveRepository(
                socket: socket,
                pending: store,
                afterCart: (_, _, _) async => true,
              ).save(ExpeditionCartRouteInternshipModel.fromJson(stage), 7, [], version: 'A' * 64);
        valid = true;
        if (applied) {
          await submit();
        } else {
          await expectLater(submit(), throwsA(isA<DataFailure>()));
        }
        expect(checks, [applied]);
        expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
        valid = false;
        await expectLater(submit(), throwsA(isA<DataFailure>()));
        expect(Hive.box<String>('pending_se_carts').length, 1);
        expect(socket.events.where((e) => !e.endsWith('.resolver')), hasLength(2));
        expect(socket.commands[0]['Operacao'], socket.commands[1]['Operacao']);
        expect(socket.commands[2]['Operacao'], isNot(socket.commands[0]['Operacao']));
      });

      test('arquiva UUID após perda da resposta e cancelamento ERP, cancel=$cancel applied=$applied', () async {
        final socket = _ResolverSocket(scope.session);
        var company = 1;
        var terminal = false;
        PendingCartStore create() => PendingCartStore(
          () async => scope,
          (row, {required confirmed}) async => throw StateError('estágio sem edição'),
          generation: () => scope.generation,
          acceptsCompany: (value) => company == value,
          resolve: (row, session) => resolveCartOperation(row, session, socket: socket),
          cancelledByErp: (row, {required confirmed}) async =>
              terminal &&
              confirmed == applied &&
              row['cancel'] == cancel &&
              (row['CodEmpresa'], row['CodSepararEstoque'], row['CodCarrinhoPercurso']) == (1, 17, 5),
        );
        final snapshot = {
          ...row,
          'cancel': cancel,
          'CodCarrinho': 9,
          'CodCarrinhoPercurso': 5,
          'ItemCarrinhoPercurso': '00001',
          'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
          'VersaoEdicao': 'A' * 64,
          'items': [],
        };
        await expectLater(
          create().run(snapshot, (session, emit) async {
            emit();
            sends++;
            throw StateError('sem resposta');
          }, (valid) => expect(valid, isFalse)),
          throwsStateError,
        );
        await Hive.close();
        Hive.init(folder.path);
        final restored = create();
        company = 2;
        socket.result = {'Aplicada': applied};
        await restored.recover();
        expect(socket.events, hasLength(1));
        company = 1;
        await restored.recover();
        final pending = Hive.box<String>('pending_se_carts');
        expect(pending.length, 1);
        final raw = pending.values.single;
        final stored = jsonDecode(raw) as Map<String, dynamic>;
        final decision = stored['resolution'] as Map<String, dynamic>;
        expect(decision['Aplicada'], applied);
        expect(decision['Operacao'], snapshot['Operacao']);
        expect(socket.events, hasLength(2));
        terminal = true;
        final key = pending.keys.single;
        for (final change in [
          {'Operacao': '7b37ae03-588c-4e79-be98-7de14217b8a5'},
          {'cancel': !cancel},
          {'VersaoEdicao': 'B' * 64},
          {'Aplicada': 1},
          {'CodCarrinho': 10},
        ]) {
          await pending.put(
            key,
            jsonEncode({
              ...stored,
              'resolution': {...decision, ...change},
            }),
          );
          await restored.recover();
          expect(pending.length, 1, reason: 'decisão inconsistente $change');
        }
        await pending.put(key, raw);
        await Hive.close();
        Hive.init(folder.path);
        scope = (server: initial.server, user: 7, generation: 2, session: 'second');
        await create().recover();
        expect(socket.events, hasLength(2), reason: 'não consultar novamente uma decisão durável');
        expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
        final saved = jsonDecode(Hive.box<String>('archived_se_carts').values.single);
        expect(saved['Operacao'], snapshot['Operacao']);
        expect(saved['Aplicada'], applied);
        expect(saved['SituacaoDocumento'], 'CANCELADA');
        expect(sends, 1);
        expect(socket.events.every((event) => event.endsWith('.resolver')), isTrue);
      });

      test('should resolve persisted UUID before review after restart cancel=$cancel applied=$applied', () async {
        var socket = _ResolverSocket(scope.session);
        PendingCartStore create() => PendingCartStore(
          () async => scope,
          generation: () => scope.generation,
          resolve: (record, session) => resolveCartOperation(record, session, socket: socket),
          (record, {required confirmed}) async {
            checks.add(confirmed);
            return valid;
          },
        );
        final store = create();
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
        final version = 'A' * 64;
        final command = cancel
            ? CartCancellationRepository(socket: socket, pending: store, afterCart: (_, _, _) async => true).cancelCart(
                CartCancellation(
                  ExpeditionCartRouteInternshipConsultationModel.fromJson(stage),
                  7,
                  [],
                  individual: false,
                  physicalScans: [],
                  version: version,
                ),
              )
            : CartSaveRepository(
                socket: socket,
                pending: store,
                afterCart: (_, _, _) async => true,
              ).save(ExpeditionCartRouteInternshipModel.fromJson(stage), 7, [], version: version);
        await expectLater(command, throwsA(isA<DataFailure>()));
        final channel = 'separacao.carrinho.${cancel ? "cancelar" : "salvar"}';
        expect(socket.events, ['first $channel', 'first $channel.resolver']);
        final operation = socket.commands.first['Operacao'];
        expect(operation, matches(cartOperationId));
        expect(checks, isEmpty);
        await Hive.close();
        Hive.init(folder.path);
        scope = (server: initial.server, user: initial.user, generation: 2, session: 'second');
        socket = _ResolverSocket(scope.session);
        final restored = create();
        valid = true;
        for (final malformed in [
          {'Aplicada': 1},
          {'Aplicada': applied, 'CodUsuario': 8},
          {'Aplicada': applied, 'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5'},
          {'Aplicada': applied, 'Itens': []},
        ]) {
          socket.result = malformed;
          await restored.recover();
          expect(checks, isEmpty);
          expect(Hive.box<String>('pending_se_carts').length, 1);
        }
        socket.result = {'Aplicada': applied};
        await restored.recover();
        expect(checks, [applied]);
        expect(socket.events, everyElement('second $channel.resolver'));
        expect(socket.commands.map((row) => row['Operacao']), everyElement(operation));
        expect(Hive.box<String>('pending_se_carts').isEmpty, isTrue);
      });
    }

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
                  version: 'A' * 64,
                ),
              )
            : CartSaveRepository(
                socket: socket,
                pending: store,
                afterCart: (_, _, _) async => false,
              ).save(ExpeditionCartRouteInternshipModel.fromJson(stage), 7, [], version: 'A' * 64);
        if (sameSession) {
          await expectLater(
            action,
            throwsA(
              isA<DataFailure>().having((e) => e.code, 'code', cancel ? 'CANCEL_UNCONFIRMED' : 'SAVE_UNCONFIRMED'),
            ),
          );
          expect(checks, isEmpty);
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
    expect(await store.recoverDocument(1, 17), isFalse);
    expect(reads, 2);
    expect(Hive.box<String>('pending_se_carts').length, 1);
    expect(await store.recoverDocument(1, 17), isTrue);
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
