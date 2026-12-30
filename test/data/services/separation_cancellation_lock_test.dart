import 'dart:async';
import 'package:data7_expedicao/data/repositories/recovery_blocks_query.dart';
import 'package:data7_expedicao/domain/services/recovery_blocks.dart';
import 'package:data7_expedicao/data/repositories/start_separation_repository.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'dart:convert';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/data/repositories/separation_cancellation_query.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import '../../support/socket_response.dart';

const keys = {'CodEmpresa': 1, 'CodSepararEstoque': 32};
const open = {...keys, 'Situacao': 'SEPARANDO', 'Bloqueado': false, 'SegundosRestantes': 0};
final held = {...open, 'Bloqueado': true, 'SegundosRestantes': 10};

class _Socket {
  String id = 'local';
  final handlers = <String, Function>{};
  List<dynamic> rows = [open];
  int reads = 0;
  int writes = 0;
  void Function()? onRead;
  void Function(Map<String, dynamic> request, Function reply)? beforeReadReply;
  void on(String event, Function callback) => handlers[event] = callback;
  void off(String event) => handlers.remove(event);
  void emit(String event, String text) {
    final request = jsonDecode(text);
    final response = request['ResponseIn'];
    if (event == 'local separacao.cancelamento.consulta' || event == 'local separacao.carrinho.recuperar.bloqueios') {
      reads++;
      onRead?.call();
      expect(request['Session'], id);
      expect(request['Where'], [
        {'key': 'CodEmpresa', 'value': 1},
        {'key': 'CodSepararEstoque', 'value': 32},
      ]);
      expect(request.containsKey('Mutation'), isFalse);
      beforeReadReply?.call(request, handlers[response]!);
      handlers[response]!(jsonEncode({...responseIdentifiers(request), 'Data': rows}));
    } else {
      writes++;
      handlers[response]!(
        jsonEncode({
          ...responseIdentifiers(request),
          'Mutation': [keys],
        }),
      );
    }
  }
}

ActiveSeparations monitor(ReadCancellationLock read) {
  final active = ActiveSeparations()..enableLock(read, (_, _) {}, (_, _) {});
  active.lock!.connection(true);
  return active;
}

void main() {
  const blocked = {
    ...keys,
    'FechamentoBloqueado': true,
    'CarrinhosBloqueados': [7],
  };
  test('F11 exige consulta exata e recusa ausência, duplicidade e tipos divergentes', () async {
    final socket = _Socket()..rows = [blocked];
    final state = await queryRecoveryBlocks(1, 32, socket: socket);
    expect(state.carts, {7});
    expect(state.closing, isTrue);
    for (final bad in [
      [],
      [blocked, blocked],
      for (final change in [
        {'CodEmpresa': 2},
        {'CodSepararEstoque': 31},
        {'CodEmpresa': 1.0},
        {'FechamentoBloqueado': 'S'},
        {'CarrinhosBloqueados': []},
        {
          'CarrinhosBloqueados': [7, 4],
        },
        {
          'CarrinhosBloqueados': [2147483648],
        },
        {
          'CarrinhosBloqueados': [1.0],
        },
        {
          'CarrinhosBloqueados': [0],
        },
        {
          'CarrinhosBloqueados': [7, 7],
        },
        {
          'CarrinhosBloqueados': ['7'],
        },
        {'CarrinhosBloqueados': null},
        {'Operacao': 'indevida'},
        {'PodeRevisar': false},
      ])
        [
          {...blocked, ...change},
        ],
    ]) {
      socket.rows = bad;
      await expectLater(queryRecoveryBlocks(1, 32, socket: socket), throwsA(anything));
    }
    expect(socket.writes, 0);
  });

  test('should reject F11 identifiers outside SQL int before sending or accepting a row', () async {
    final socket = _Socket();
    const max = 2147483647;
    for (final key in [(max + 1, 32), (1, max + 1), (0, 32), (1, -1)]) {
      await expectLater(queryRecoveryBlocks(key.$1, key.$2, socket: socket), throwsFormatException);
      expect(
        () => RecoveryBlocks.parse({...blocked, 'CodEmpresa': key.$1, 'CodSepararEstoque': key.$2}, key.$1, key.$2),
        throwsFormatException,
      );
    }
    expect(socket.reads, 0);
    final state = RecoveryBlocks.parse(
      {
        'CodEmpresa': max,
        'CodSepararEstoque': max,
        'FechamentoBloqueado': false,
        'CarrinhosBloqueados': [1, max],
      },
      max,
      max,
    );
    expect(state.carts, {1, max});
    expect(state.closing, isFalse);
  });

  test('should invalidate editing until a fresh F11 query returns a consistent list', () async {
    final socket = _Socket();
    final guard = RecoveryGuard((c, d) => queryRecoveryBlocks(c, d, socket: socket), (_, _, _, _) async => 7, () {});
    const key = (1, 32);
    const free = {...keys, 'FechamentoBloqueado': false, 'CarrinhosBloqueados': <int>[]};
    socket.rows = [free];
    expect(await guard.refresh(key), isTrue);
    for (final ids in [
      <int>[],
      [9, 7],
      [7, 7],
      [2147483648],
    ]) {
      final revision = guard.revision(key);
      socket.rows = [
        {...blocked, 'CarrinhosBloqueados': ids},
      ];
      expect(await guard.refresh(key), isFalse);
      expect(guard.revision(key), greaterThan(revision));
      expect(guard.message(key, 7), RecoveryGuard.unavailable);
      await expectLater(guard.verify(key, 'separacao.item.bipar', {'CodCarrinho': 7}), throwsA(anything));
      socket.rows = [free];
      expect(await guard.refresh(key), isTrue);
      expect(guard.message(key, 7), isNull);
    }
  });

  for (final field in ['ResponseIn', 'Session']) {
    for (final missing in [true, false]) {
      test('should ignore foreign F11 releases and errors when $field missing=$missing', () async {
        final socket = _Socket()..rows = [blocked];
        socket.beforeReadReply = (request, reply) {
          final other = responseIdentifiers(request);
          if (missing) {
            other.remove(field);
          } else {
            other[field] = '${other[field]} ';
          }
          reply(
            jsonEncode({
              ...other,
              'Error': ['[50092] Outra tentativa'],
            }),
          );
          reply({
            ...other,
            'Data': [
              {...blocked, 'FechamentoBloqueado': false, 'CarrinhosBloqueados': []},
            ],
          });
        };
        final state = await queryRecoveryBlocks(1, 32, socket: socket);
        expect(state.closing, isTrue);
        expect(state.carts, {7});
        expect(socket.reads, 1);
        expect(socket.handlers, isEmpty);
      });
    }
  }

  test('F11 bloqueia apenas o carrinho com sobra e o fechamento, preserva F5 e resolução', () async {
    var state = RecoveryBlocks.parse(blocked, 1, 32);
    final active = monitor((_, _) async => CancellationStatus.parse(open))
      ..enableRecovery((_, _) async => state, (c, d, r, i) async => i == '00001' ? 7 : 8);
    for (final event in [
      'separacao.carrinho.abrir',
      'separacao.carrinho.salvar',
      'separacao.carrinho.cancelar',
      'separacao.item.bipar',
      'separacao.falta.registro',
      'separacao.falta.correcao',
    ]) {
      await expectLater(active.verifyMutation(event, {...keys, 'CodCarrinho': 7}), throwsA(anything));
      expect(await active.verifyMutation(event, {...keys, 'CodCarrinho': 8}), isTrue);
    }
    for (final event in ['separacao.item.insert', 'separacao.item.delete', 'separacao.item.update']) {
      final row = {...keys, 'CodCarrinhoPercurso': 1, 'ItemCarrinhoPercurso': '00001'};
      await expectLater(active.verifyMutation(event, row), throwsA(anything));
      expect(await active.verifyMutation(event, {...row, 'ItemCarrinhoPercurso': '00002'}), isTrue);
    }
    await expectLater(active.verifyMutation('separacao.finalizar', keys), throwsA(anything));
    expect(await active.verifyMutation('separar.update', keys), isTrue);
    expect(active.prepareMutation('separacao.carrinho.salvar.resolver', keys), isNull);
    state = const RecoveryBlocks(false, {7});
    expect(await active.verifyMutation('separacao.finalizar', keys), isTrue);
    expect(active.recovery!.message((1, 32), 7), RecoveryGuard.pending);
    state = const RecoveryBlocks(false, {});
    expect(await active.verifyMutation('separacao.carrinho.salvar', {...keys, 'CodCarrinho': 7}), isTrue);
    expect(active.recovery!.message((1, 32), 7), isNull);
  });

  test('F11 mantém F5 e resolução disponíveis na falha e exige consulta para liberar cada carrinho', () async {
    RecoveryBlocks? state;
    final active = monitor((_, _) async => CancellationStatus.parse(open))
      ..enableRecovery((_, _) async => state ?? (throw StateError('sem consulta')), (_, _, _, _) async => 7);
    Future<bool> scan(int id) => active.verifyMutation('separacao.item.bipar', {...keys, 'CodCarrinho': id});
    await expectLater(scan(7), throwsA(anything));
    expect(active.recovery!.message((1, 32), 7), RecoveryGuard.unavailable);
    expect(await active.verifyMutation('separar.update', keys), isTrue);
    expect(active.prepareMutation('separacao.carrinho.cancelar.resolver', keys), isNull);
    state = const RecoveryBlocks(true, {7});
    expect(await scan(8), isTrue);
    await expectLater(scan(7), throwsA(anything));
    expect(active.recovery!.message((1, 32), 7), RecoveryGuard.pending);
    state = const RecoveryBlocks(false, {});
    expect(await scan(7), isTrue);
  });

  test('F11 interrompe antes de marcar o envio mesmo se a reserva ERP está livre', () async {
    final socket = _Socket();
    final active = monitor((company, id) => queryCancellation(company, id, socket: socket))
      ..enableRecovery((_, _) async => const RecoveryBlocks(true, {7}), (_, _, _, _) async => 7);
    final previous = SocketRequestHelper.prepareMutation;
    final verify = SocketRequestHelper.verifyMutation;
    SocketRequestHelper.prepareMutation = active.prepareMutation;
    SocketRequestHelper.verifyMutation = active.verifyMutation;
    addTearDown(() {
      active.clear();
      SocketRequestHelper.prepareMutation = previous;
      SocketRequestHelper.verifyMutation = verify;
    });
    var marked = 0;
    Future<void> save(int cart) async {
      await SocketRequestHelper.mutation<Map<String, dynamic>>(
        socket: socket,
        baseEvent: 'separacao.carrinho.salvar',
        entityJson: {...keys, 'CodCarrinho': cart},
        beforeEmit: () => marked++,
        fromJson: (row) => row,
      );
    }

    await expectLater(save(7), throwsA(anything));
    expect(marked, 0);
    expect(socket.writes, 0);
    await save(8);
    expect(marked, 1);
    expect(socket.writes, 1);
    expect(socket.reads, 1);
  });

  test('F11 descarta resposta anterior a aviso, reconexão e troca de operador', () async {
    final earlier = Completer<RecoveryBlocks>();
    var read = earlier.future;
    final active = ActiveSeparations()..enableRecovery((_, _) => read, (_, _, _, _) async => 7);
    final guard = active.recovery!;
    final allowed = active.beginEdit(1, 32);
    final old = guard.refresh((1, 32));
    read = Future.value(const RecoveryBlocks(true, {7}));
    expect(await guard.refresh((1, 32), suspend: true), isTrue);
    earlier.complete(const RecoveryBlocks(false, {}));
    expect(await old, isFalse);
    expect(allowed(), isFalse);
    expect(guard.message((1, 32), 7), RecoveryGuard.pending);
    final reconnect = guard.refresh((1, 32));
    active.suspendEditors();
    expect(await reconnect, isFalse);
    read = Future.error(StateError('offline'));
    expect(await guard.refresh((1, 32)), isFalse);
    expect(guard.message((1, 32), 8), RecoveryGuard.unavailable);
    read = Future.value(const RecoveryBlocks(false, {}));
    final previous = guard.refresh((1, 32));
    active.clear();
    expect(await previous, isFalse);
    expect(guard.message((1, 32), 7), isNotNull);
  });

  for (final status in ['SEPARADO', 'SEPARADO PARCIAL', 'PENDENCIA ESTOQUE', 'CONFERIDO', 'EM PAUSA']) {
    test('reserva livre com $status impede entrada, gravação e retomada após aborto ou expiração', () {
      fakeAsync((time) {
        final row = CancellationStatus.parse({...open, 'Situacao': status});
        final active = monitor((_, _) async => row);
        final lock = active.lock!;
        final allowed = active.beginEdit(1, 32);
        lock.refresh(1, 32, beforeWrite: true).then((ok) => expect(ok, isFalse));
        time.flushMicrotasks();
        expect(allowed(), isFalse);
        expect(active.cancelled(1, 32), isFalse);
        expect(active.prepareMutation('separacao.carrinho.salvar.resolver', keys), isNull);
        expect(active.blocked(2, 32), isFalse);
        for (final abort in [true, false]) {
          lock.receive(CancellationStatus.parse(held));
          if (abort) lock.receive(CancellationStatus.parse(open));
          time.elapse(const Duration(seconds: 10));
          expect(lock.phase(1, 32), CancellationPhase.readOnly);
          expect(active.beginEdit(1, 32)(), isFalse);
        }
      });
    });
  }

  test('documento fechado invalida consulta livre em andamento e CANCELADA permanece terminal', () async {
    final response = Completer<CancellationStatus>();
    final active = monitor((_, _) => response.future);
    final lock = active.lock!;
    final pending = lock.refresh(1, 32);
    lock.checkDocument(1, 32, 'SEPARADO');
    response.complete(CancellationStatus.parse(open));
    expect(await pending, isFalse);
    expect(lock.phase(1, 32), CancellationPhase.readOnly);
    lock.receive(CancellationStatus.parse({...open, 'Situacao': 'CANCELADA'}));
    lock.checkDocument(1, 32, 'CONFERIDO');
    expect(active.cancelled(1, 32), isTrue);
  });

  test('consulta preventiva concorrente livre não supera fechamento já recebido', () async {
    final first = Completer<CancellationStatus>();
    var reads = 0;
    final active = monitor(
      (_, _) async => ++reads == 1 ? await first.future : CancellationStatus.parse({...open, 'Situacao': 'CONFERIDO'}),
    );
    final pending = active.verifyMutation('separacao.item.insert', keys);
    expect(await active.verifyMutation('separacao.carrinho.salvar', keys), isFalse);
    first.complete(CancellationStatus.parse(open));
    expect(await pending, isFalse);
    expect(active.blocked(1, 32), isTrue);
  });

  test('cancelamento definitivo prevalece sobre aviso temporário na mesma conexão', () async {
    final response = Completer<CancellationStatus>();
    final active = monitor((_, _) => response.future);
    final pending = active.lock!.refresh(1, 32);
    active.lock!.receive(CancellationStatus.parse(held));
    response.complete(CancellationStatus.parse({...open, 'Situacao': 'CANCELADA'}));
    expect(await pending, isFalse);
    expect(active.cancelled(1, 32), isTrue);
  });

  test('consulta exata valida envelope, identidade, quantidade de linhas e duração', () async {
    final socket = _Socket();
    expect((await queryCancellation(1, 32, socket: socket)).locked, isFalse);
    for (final rows in <List<dynamic>>[
      [],
      [open, open],
      [
        {...open, 'Situacao': 'NÃO LOCALIZADO'},
      ],
      [
        {...open, 'Situacao': 'DESCONHECIDA'},
      ],
      [
        {...open, 'CodEmpresa': 2},
      ],
      [
        {...open, 'CodSepararEstoque': 33},
      ],
      [
        {...open, 'Bloqueado': 0},
      ],
      [
        {...held, 'SegundosRestantes': 11},
      ],
      [
        {...held, 'SegundosRestantes': -1},
      ],
      [
        {...open, 'SegundosRestantes': 1},
      ],
      [
        {...open, 'Operacao': 'extra'},
      ],
    ]) {
      socket.rows = rows;
      await expectLater(queryCancellation(1, 32, socket: socket), throwsA(anything));
    }
    expect(socket.writes, 0);
  });

  test('início não contorna a consulta com identificadores inválidos', () {
    final active = monitor((_, _) async => CancellationStatus.parse(open));
    for (final row in [
      {'CodEmpresa': 1},
      {...keys, 'CodEmpresa': 0},
      {...keys, 'CodSepararEstoque': '32'},
    ]) {
      expect(() => active.prepareMutation('separacao.iniciar', row), throwsFormatException);
    }
  });

  test('resposta terminal da conexão anterior não cancela o documento da nova sessão', () async {
    final delayed = Completer<CancellationStatus>();
    var reads = 0;
    final active = monitor((_, _) async => ++reads == 1 ? delayed.future : CancellationStatus.parse(open));
    final lock = active.lock!;
    final old = lock.refresh(1, 32);
    lock.connection(false);
    lock.connection(true);
    expect(await lock.refresh(1, 32), isTrue);
    delayed.complete(CancellationStatus.parse({...open, 'Situacao': 'CANCELADA'}));
    expect(await old, isFalse);
    expect(active.blocked(1, 32), isFalse);
  });

  test('início transacional consulta a reserva e não emite se bloqueado', () async {
    final socket = _Socket()..rows = [held];
    final active = monitor((c, d) => queryCancellation(c, d, socket: socket));
    final previous = SocketRequestHelper.prepareMutation;
    final previousCheck = SocketRequestHelper.verifyMutation;
    SocketRequestHelper.prepareMutation = active.prepareMutation;
    SocketRequestHelper.verifyMutation = active.verifyMutation;
    addTearDown(() {
      active.clear();
      SocketRequestHelper.prepareMutation = previous;
      SocketRequestHelper.verifyMutation = previousCheck;
    });
    await expectLater(
      StartSeparationRepository(
        socket: socket,
      ).start(company: 1, document: 32, user: 7, sector: 3, validateAccess: () async => true),
      throwsA(anything),
    );
    expect(socket.reads, 1);
    expect(socket.writes, 0);
    expect(active.blocked(1, 32), isTrue);
  });

  test('reserva duplicada não prorroga prazo e situação inválida não libera na expiração', () {
    fakeAsync((time) {
      var reads = 0;
      final active = monitor((_, _) async {
        reads++;
        return CancellationStatus.parse({...open, 'Situacao': reads == 1 ? 'DESCONHECIDA' : 'SEPARANDO'});
      });
      final lock = active.lock!;
      lock.receive(CancellationStatus.parse(held));
      time.elapse(const Duration(seconds: 9));
      lock.receive(CancellationStatus.parse(held));
      time.elapse(const Duration(seconds: 1));
      expect(reads, 1);
      expect(lock.phase(1, 32), CancellationPhase.failed);
      expect(active.blocked(1, 32), isTrue);
      lock.receive(CancellationStatus.parse(open));
      lock.receive(CancellationStatus.parse(open));
      time.flushMicrotasks();
      expect(reads, 2);
      expect(active.blocked(1, 32), isFalse);
    });
  });

  test('expiração de 10 s não libera sem servidor e renovação agenda nova leitura', () {
    fakeAsync((time) {
      final response = Completer<CancellationStatus>();
      var calls = 0;
      final active = monitor((_, _) async => ++calls == 1 ? response.future : CancellationStatus.parse(open));
      final lock = active.lock!;
      final pending = active.prepareMutation('separacao.item.insert', keys)!;
      lock.receive(CancellationStatus.parse(held));
      expect(active.blocked(1, 32), isTrue);
      expect(active.blocked(2, 32), isFalse);
      expect(active.blocked(1, 31), isFalse);
      expect(active.prepareMutation('separacao.carrinho.salvar.resolver', keys), isNull);
      time.elapse(const Duration(seconds: 9));
      expect(calls, 0);
      time.elapse(const Duration(seconds: 1));
      expect(calls, 1);
      expect(active.blocked(1, 32), isTrue);
      response.complete(CancellationStatus.parse({...held, 'SegundosRestantes': 2}));
      time.flushMicrotasks();
      expect(active.blocked(1, 32), isTrue);
      time.elapse(const Duration(seconds: 2));
      expect(calls, 2);
      expect(active.blocked(1, 32), isFalse);
      expect(pending, throwsStateError);
    });
  });

  for (final fails in [true, false]) {
    test('liberação durante a consulta de expiração supera leitura antiga (falha: $fails)', () {
      fakeAsync((time) {
        final old = Completer<CancellationStatus>();
        final fresh = Completer<CancellationStatus>();
        var reads = 0;
        final active = monitor((_, _) => ++reads == 1 ? old.future : fresh.future);
        final lock = active.lock!;
        lock.receive(CancellationStatus.parse(held));
        time.elapse(const Duration(seconds: 10));
        expect(reads, 1);
        lock.receive(CancellationStatus.parse(open));
        expect(reads, 2);
        if (fails) {
          old.completeError(StateError('consulta anterior'));
        } else {
          old.complete(CancellationStatus.parse(held));
        }
        time.flushMicrotasks();
        expect(active.blocked(1, 32), isTrue);
        fresh.complete(CancellationStatus.parse(open));
        time.flushMicrotasks();
        expect(active.blocked(1, 32), isFalse);
        time.elapse(const Duration(seconds: 12));
        expect(reads, 2);
      });
    });
  }

  for (final renewed in [false, true]) {
    test('bloqueio após liberação consulta imediatamente e respeita reserva renovada: $renewed', () {
      fakeAsync((time) {
        final response = Completer<CancellationStatus>();
        var reads = 0;
        final active = monitor((_, _) async => ++reads == 2 ? response.future : CancellationStatus.parse(open));
        final lock = active.lock!;
        lock.receive(CancellationStatus.parse(open));
        time.flushMicrotasks();
        final attempt = active.beginEdit(1, 32);
        lock.receive(CancellationStatus.parse(held));
        expect(active.blocked(1, 32), isTrue);
        expect(reads, 2);
        response.complete(CancellationStatus.parse(renewed ? {...held, 'SegundosRestantes': 3} : open));
        time.flushMicrotasks();
        expect(active.blocked(1, 32), renewed);
        expect(attempt(), isFalse);
        time.elapse(const Duration(seconds: 3));
        expect(active.blocked(1, 32), isFalse);
        expect(reads, renewed ? 3 : 2);
      });
    });
  }

  test('liberação antiga não abre edição entre dois avisos, mesmo por um instante', () async {
    final responses = [Completer<CancellationStatus>(), Completer<CancellationStatus>()];
    var reads = 0;
    final active = monitor((_, _) => responses[reads++].future);
    final lock = active.lock!;
    final closed = CancellationStatus.parse({...open, 'Situacao': 'SEPARADO'});
    active.observe(lock, () => expect(active.blocked(1, 32), isTrue));
    lock.receive(CancellationStatus.parse(open));
    lock.receive(closed);
    expect(reads, 1);
    responses.first.complete(CancellationStatus.parse(open));
    await Future<void>.delayed(Duration.zero);
    expect(reads, 2);
    expect(active.beginEdit(1, 32)(), isFalse);
    responses.last.complete(closed);
    await Future<void>.delayed(Duration.zero);
    expect(lock.phase(1, 32), CancellationPhase.readOnly);
  });

  test('releitura fechada preserva vencimento original e consulta a reserva renovada', () {
    fakeAsync((time) {
      var reads = 0;
      final active = monitor(
        (_, _) async => CancellationStatus.parse(
          ++reads == 1 ? {...held, 'SegundosRestantes': 2} : {...open, 'Situacao': 'CONFERIDO'},
        ),
      );
      final lock = active.lock!;
      lock.receive(CancellationStatus.parse(held));
      time.elapse(const Duration(seconds: 7));
      lock.checkDocument(1, 32, 'SEPARADO');
      lock.receive(CancellationStatus.parse(held));
      expect(lock.phase(1, 32), CancellationPhase.readOnly);
      time.elapse(const Duration(seconds: 3));
      expect(reads, 1);
      expect(lock.phase(1, 32), CancellationPhase.locked);
      time.elapse(const Duration(seconds: 2));
      expect(reads, 2);
      expect(lock.phase(1, 32), CancellationPhase.readOnly);
    });
  });

  for (final renewed in [true, false]) {
    test('agrupa bloqueios após liberação sem consultas paralelas, renovada: $renewed', () {
      fakeAsync((time) {
        final pending = Completer<CancellationStatus>();
        var reads = 0;
        final active = monitor((_, _) async => ++reads == 2 ? pending.future : CancellationStatus.parse(open));
        final lock = active.lock!;
        lock.receive(CancellationStatus.parse(open));
        time.flushMicrotasks();
        for (var i = 0; i < 3; i++) {
          lock.receive(CancellationStatus.parse(held));
        }
        expect(reads, 2);
        expect(active.blocked(1, 32), isTrue);
        pending.complete(CancellationStatus.parse(renewed ? held : open));
        time.flushMicrotasks();
        expect(reads, renewed ? 2 : 3);
        expect(active.blocked(1, 32), renewed);
        time.elapse(const Duration(seconds: 10));
        expect(active.blocked(1, 32), isFalse);
        expect(reads, 3);
      });
    });
  }

  test('reconexão descarta consulta agrupada antiga e sua continuação', () async {
    var reads = 0;
    final previous = Completer<CancellationStatus>();
    final active = monitor((_, _) async => ++reads == 1 ? previous.future : CancellationStatus.parse(held));
    final lock = active.lock!;
    lock.receive(CancellationStatus.parse(open));
    lock.receive(CancellationStatus.parse(open));
    lock.connection(false);
    lock.connection(true);
    expect(await lock.refresh(1, 32), isFalse);
    previous.complete(CancellationStatus.parse(open));
    await Future<void>.delayed(Duration.zero);
    expect(reads, 2);
    expect(lock.phase(1, 32), CancellationPhase.locked);
    active.clear();
  });

  test('liberações durante a releitura inconclusiva agrupam uma consulta adicional', () async {
    final old = Completer<CancellationStatus>();
    var reads = 0;
    final active = monitor((_, _) async => ++reads == 1 ? old.future : CancellationStatus.parse(open));
    for (var i = 0; i < 3; i++) {
      active.lock!.receive(CancellationStatus.parse(open));
    }
    expect(reads, 1);
    old.complete(CancellationStatus.parse(held));
    await Future<void>.delayed(Duration.zero);
    expect(reads, 2);
    expect(active.blocked(1, 32), isFalse);
  });

  test('liberação atrasada, resposta antiga, troca de servidor e cancelamento definitivo', () async {
    final queries = <Completer<CancellationStatus>>[];
    final active = monitor((_, _) {
      final pending = Completer<CancellationStatus>();
      queries.add(pending);
      return pending.future;
    });
    final lock = active.lock!;
    lock.receive(CancellationStatus.parse(open));
    expect(active.blocked(1, 32), isTrue);
    lock.receive(CancellationStatus.parse(held));
    queries.single.complete(CancellationStatus.parse(open));
    await Future<void>.delayed(Duration.zero);
    expect(lock.phase(1, 32), CancellationPhase.locked);
    lock.receive(CancellationStatus.parse(open));
    active.clear();
    lock.connection(true);
    queries.last.complete(CancellationStatus.parse(held));
    await Future<void>.delayed(Duration.zero);
    expect(active.blocked(1, 32), isFalse);
    lock.receive(CancellationStatus.parse(open));
    lock.receive(CancellationStatus.parse({...open, 'Situacao': 'CANCELADA'}));
    queries.last.complete(CancellationStatus.parse(open));
    await Future<void>.delayed(Duration.zero);
    expect(active.cancelled(1, 32), isTrue);
    expect(await lock.refresh(1, 32), isFalse);
  });

  for (final event in [
    'separacao.item.insert',
    'separacao.item.bipar',
    'separacao.carrinho.abrir',
    'separacao.carrinho.salvar',
    'separacao.carrinho.cancelar',
    'separacao.falta.registro',
  ]) {
    test('aviso perdido bloqueia $event antes do emit, sem reenvio ao liberar', () async {
      final socket = _Socket()..rows = [held];
      final active = monitor((company, id) => queryCancellation(company, id, socket: socket));
      final previous = SocketRequestHelper.prepareMutation;
      final previousCheck = SocketRequestHelper.verifyMutation;
      SocketRequestHelper.prepareMutation = active.prepareMutation;
      SocketRequestHelper.verifyMutation = active.verifyMutation;
      addTearDown(() {
        active.clear();
        SocketRequestHelper.prepareMutation = previous;
        SocketRequestHelper.verifyMutation = previousCheck;
      });
      var marked = 0;
      Future<void> write() async {
        await SocketRequestHelper.mutation<Map<String, dynamic>>(
          socket: socket,
          baseEvent: event,
          entityJson: keys,
          beforeEmit: () => marked++,
          fromJson: (row) => row,
        );
      }

      await expectLater(write(), throwsA(anything));
      expect(socket.reads, 1);
      expect(socket.writes, 0);
      expect(marked, 0);
      socket.rows = [open];
      expect(await active.lock!.refresh(1, 32), isTrue);
      expect(socket.writes, 0);
      socket.rows = [
        {...open, 'Situacao': 'SEPARADO'},
      ];
      await expectLater(write(), throwsA(anything));
      expect(socket.writes, 0);
      expect(marked, 0);
      socket.rows = [open];
      expect(await active.lock!.refresh(1, 32), isTrue);
      socket.onRead = SessionGeneration.advance;
      await expectLater(write(), throwsA(anything));
      expect(socket.writes, 0);
      expect(marked, 0);
      socket.onRead = null;
      await write();
      expect(socket.writes, 1);
      expect(marked, 1);
    });
  }
}
