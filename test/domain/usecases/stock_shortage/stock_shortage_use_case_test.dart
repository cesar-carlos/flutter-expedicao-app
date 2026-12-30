import 'dart:async';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';

class MemoryInbox implements IRecoveryInbox {
  final _events = StreamController<RecoveryNotice>();
  RecoveryNotice? _next;
  @override
  Stream<RecoveryNotice> get results => _events.stream;
  @override
  Future<void> save(String scope, int login, StockShortageLine line, String uuid, RecoveryOutcome outcome) async {
    _next = RecoveryNotice(uuid, line, outcome, () => true, () async {});
  }

  @override
  Future<void> restore(String scope, int company, int login, bool Function() current) async {
    if (_next != null && current()) _events.add(_next!);
    _next = null;
  }
}

class MemoryPendingStore implements IStockShortagePendingStore {
  final values = <String, StockShortageCommand>{};
  bool failWrite = false;
  @override
  Future<List<StockShortageLine>> lines(String scope, int company) async => [
    for (final entry in values.entries)
      if (entry.key.startsWith('$scope/$company/'))
        StockShortageLine(
          company,
          entry.value.payload['CodSepararEstoque'] as int,
          entry.value.payload['Item'] as String,
        ),
  ];
  @override
  Future<StockShortageCommand?> read(String scope, StockShortageLine line) async => values['$scope/${line.key}'];
  @override
  Future<void> write(String scope, StockShortageLine line, StockShortageCommand command) async {
    if (failWrite) throw StateError('disk full');
    values['$scope/${line.key}'] = command;
  }

  @override
  Future<void> remove(String scope, StockShortageLine line) async {
    values.remove('$scope/${line.key}');
  }

  @override
  Future<bool> hasPending(String scope, int company, int separation) async =>
      values.keys.any((key) => key.startsWith('$scope/$company/$separation/'));
}

class FakeShortageRepository implements IStockShortageRepository {
  final calls = <StockShortageCommand>[];
  final resolved = <StockShortageCommand>[];
  void Function()? onResolve;
  bool applied = true;
  @override
  Future<Result<bool>> resolve(StockShortageCommand command, {bool Function()? allowed}) async {
    resolved.add(command);
    onResolve?.call();
    return result.isError() ? Failure(result.exceptionOrNull()!) : Success(applied);
  }

  Result<Map<String, dynamic>> result = Success(<String, dynamic>{});
  StockShortageContext? contextValue;
  Result<StockShortageContext>? registrationContextResult;
  final contextModes = <bool>[];
  @override
  Future<Result<StockShortageContext>> context(
    StockShortageLine line, {
    required int user,
    required int sector,
    required bool correction,
  }) async {
    contextModes.add(correction);
    return !correction && registrationContextResult != null ? registrationContextResult! : Success(contextValue!);
  }

  @override
  Future<Result<Map<String, dynamic>>> execute(StockShortageCommand command) async {
    calls.add(command);
    return result;
  }
}

StockShortageContext shortageContext({bool correction = false, String? shortage, String? reason}) =>
    StockShortageContext(
      reason: reason,
      line: StockShortageLine(1, 20, '00001'),
      revision: 'a' * 64,
      description: 'Produto teste',
      unit: 'UN',
      product: 10,
      location: 1,
      demand: StockShortageQuantity.parse('10'),
      physical: StockShortageQuantity.parse('7'),
      shortage: StockShortageQuantity.parse(shortage ?? (correction ? '2' : '0')),
      correctionFields: correction
          ? {
              'Ocorrencia': '10000000-0000-4000-8000-000000000001',
              'ItemMarca': '00009',
              'CodCarrinho': 8,
              'CodCarrinhoPercurso': 9,
              'ItemCarrinhoPercurso': '00002',
            }
          : {},
    );

void main() {
  late MemoryInbox inbox;
  late MemoryPendingStore store;
  late FakeShortageRepository repo;
  late StockShortageUseCase useCase;
  setUp(() {
    inbox = MemoryInbox();
    store = MemoryPendingStore();
    repo = FakeShortageRepository();
    useCase = StockShortageUseCase(
      inbox: inbox,
      review: (_, _, _) async {},
      repository: repo,
      store: store,
      newOperation: () => '20000000-0000-4000-8000-000000000001',
    );
  });
  StockShortageCommand prepare({String total = '3', String reason = 'Não encontrado', bool correction = false}) =>
      useCase.prepare(
        context: shortageContext(correction: correction),
        input: total,
        reason: reason,
        login: 11,
        user: 1,
        sector: 0,
        session: 'original-session',
        selection: {'CodCarrinho': 5, 'CodCarrinhoPercurso': 6, 'ItemCarrinhoPercurso': '00001'},
      );

  test('F9 aguarda todas as bipagens da mesma linha sem bloquear outra', () async {
    final line = shortageContext().line;
    final release1 = useCase.lineEdits.acquire(1, 20, line.item, shortage: false);
    final release2 = useCase.lineEdits.acquire(1, 20, line.item, shortage: false);
    final other = useCase.lineEdits.acquire(1, 20, '00002', shortage: false);
    for (final release in [release1, release2]) {
      expect(
        (await useCase('scope', line, prepare())).exceptionOrNull(),
        isA<StockShortageFailure>().having((e) => e.code, 'code', 'LINE_BUSY'),
      );
      release();
    }
    expect(repo.calls, isEmpty);
    expect(store.values, isEmpty);
    await useCase('scope', line, prepare());
    expect(repo.calls, hasLength(1));
    other();
  });
  for (final correction in [true, false]) {
    test('should archive F9 only after ERP proof and a durable decision correction=$correction', () async {
      final line = shortageContext().line;
      final original = prepare(correction: correction);
      await store.write('scope', line, original);
      repo.applied = correction;
      var complete = false;
      var reviewed = 0;
      Future<void> recover(int document) => StockShortageUseCase(
        repository: repo,
        store: store,
        inbox: inbox,
        newOperation: () => fail('novo UUID'),
        review: (_, _, _) async {
          reviewed++;
        },
        archiveCancelled: (scope, command, current) async {
          expect(current(), isTrue);
          expect((await store.read(scope, line))?.applied, correction);
          expect(command.applied, correction);
          if (!complete) throw StateError('Estágio divergente');
          return true;
        },
      ).recover(scope: 'scope', company: 1, document: document, login: 11, user: 1, sector: 0, current: () => true);
      await recover(21);
      expect(repo.resolved, isEmpty);
      await recover(20);
      expect(store.values.values.single.applied, correction);
      complete = true;
      final notice = inbox.results.first;
      await recover(20);
      expect(store.values, isEmpty);
      expect(
        (await notice).outcome,
        correction ? RecoveryOutcome.shortageArchivedApplied : RecoveryOutcome.shortageArchivedSealed,
      );
      expect(repo.resolved, [original]);
      expect(repo.calls, isEmpty);
      expect(reviewed, 0);
    });

    test('reconexão resolve F9 por UUID original, isolando o operador, correção=$correction', () async {
      final line = shortageContext().line;
      final original = prepare(correction: correction);
      await store.write('scope', line, original);
      var current = true;
      final refreshed = <(int, int, bool)>[];
      final subscription = inbox.results.listen(
        (r) => refreshed.add((r.line.company, r.line.separation, r.outcome == RecoveryOutcome.shortageApplied)),
      );
      addTearDown(subscription.cancel);
      Future<void> recover({int login = 11, int sector = 0, int user = 1}) =>
          useCase.recover(scope: 'scope', company: 1, login: login, user: user, sector: sector, current: () => current);
      await recover(login: 12);
      await recover(user: 2);
      await recover(sector: 1);
      expect(repo.resolved, isEmpty);
      repo.onResolve = () => current = false;
      await recover();
      expect(store.values.values.single, same(original));
      expect(refreshed, isEmpty);
      current = true;
      repo.onResolve = null;
      repo.applied = correction;
      await recover();
      await recover();
      expect(repo.resolved, [original, original]);
      expect(repo.calls, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(refreshed, [(1, 20, correction)]);
      expect(store.values, isEmpty);
    });
  }
  test('pendência de carrinho impede registro e correção sem criar pendência de falta', () async {
    final blocked = StockShortageUseCase(
      inbox: inbox,
      review: (_, _, _) async {},
      repository: repo,
      store: store,
      newOperation: () => 'unused',
      guardItems: <T>(company, document, edit) async => throw DataFailure(code: 'CART_PENDING', message: 'Pendente'),
    );
    for (final correction in [false, true]) {
      final result = await blocked('scope', shortageContext().line, prepare(correction: correction));
      expect(result.exceptionOrNull(), isA<DataFailure>().having((e) => e.code, 'code', 'CART_PENDING'));
    }
    expect(repo.calls, isEmpty);
    expect(store.values, isEmpty);
  });

  test('should preserve exact total and selected stage when registering', () {
    final command = prepare(total: '2,9999');
    expect(command.payload['Total'], '2.9999');
    expect(command.payload['CodCarrinho'], 5);
    expect(command.payload.containsKey('Situacao'), isFalse);
  });
  test('should reject registering a second occurrence when context already has shortage', () {
    expect(
      () => useCase.prepare(
        context: shortageContext(shortage: '2'),
        input: '3',
        reason: 'Contagem',
        login: 11,
        user: 1,
        sector: 0,
        session: 'session',
        selection: {'CodCarrinho': 5, 'CodCarrinhoPercurso': 6, 'ItemCarrinhoPercurso': '00001'},
      ),
      throwsA(isA<StockShortageFailure>().having((failure) => failure.code, 'code', '50090')),
    );
    expect(repo.calls, isEmpty);
  });
  test('should preserve original mark destination when correcting', () {
    final command = prepare(correction: true);
    expect(command.event, 'separacao.falta.correcao');
    expect(command.payload['CodCarrinho'], 8);
    expect(command.payload['Item'], '00001');
    expect(command.payload['ItemMarca'], '00009');
  });
  for (final total in ['0', '3.0001', '-1', '1.00001']) {
    test('should reject invalid total $total', () => expect(() => prepare(total: total), throwsA(isA<AppFailure>())));
  }
  test('should require a meaningful reason', () => expect(() => prepare(reason: ' '), throwsA(isA<AppFailure>())));
  for (final applied in [true, false]) {
    test('mantém o bloqueio até reler após falha manual e reinício, aplicada=$applied', () async {
      final line = shortageContext().line;
      final original = prepare();
      var fail = true;
      var current = true;
      var reviews = 0;
      StockShortageUseCase start() => StockShortageUseCase(
        inbox: inbox,
        repository: repo,
        store: store,
        newOperation: () => throw StateError('novo UUID'),
        review: (command, background, valid) async {
          reviews++;
          final stored = await store.read('scope', line);
          expect(stored!.payload, original.payload);
          expect(stored.applied, applied);
          if (fail) throw StateError('offline');
          if (reviews == 3) current = false;
        },
      );
      repo.applied = applied;
      if (!applied) repo.result = Failure(const StockShortageFailure('Timeout'));
      final first = start();
      final saved = await first('scope', line, original);
      if (!applied) {
        repo.result = Success(<String, dynamic>{});
        await first('scope', line, original, resolveOnly: true);
      }
      expect(saved.isError(), isTrue);
      expect(await store.hasPending('scope', 1, 20), isTrue);
      expect((await first('scope', line, original, resolveOnly: true)).isError(), isTrue);
      expect(await store.hasPending('scope', 1, 20), isTrue);
      final restarted = start();
      final notices = <RecoveryNotice>[];
      final subscription = inbox.results.listen(notices.add);
      addTearDown(subscription.cancel);
      Future<void> recover() =>
          restarted.recover(scope: 'scope', company: 1, login: 11, user: 1, sector: 0, current: () => current);
      fail = false;
      await recover();
      expect(await store.hasPending('scope', 1, 20), isTrue);
      expect(notices, isEmpty);
      current = true;
      await recover();
      await Future<void>.delayed(Duration.zero);
      expect(notices.single.outcome == RecoveryOutcome.shortageApplied, applied);
      expect(await store.hasPending('scope', 1, 20), isFalse);
      expect(repo.calls, [original]);
      expect(repo.resolved, applied ? isEmpty : [original]);
    });
  }

  for (final correction in [false, true]) {
    test('50091 preserva comando e resolve sem repetir F9, correção=$correction', () async {
      final command = prepare(correction: correction);
      final line = shortageContext().line;
      repo.result = Failure(const StockShortageFailure('Conflito', code: '50091'));
      await useCase('scope', line, command);
      expect(await store.read('scope', line), same(command));
      await useCase('scope', line, command, resolveOnly: true);
      expect(await store.read('scope', line), same(command));
      repo.result = Success(<String, dynamic>{});
      repo.applied = false;
      await useCase('scope', line, command, resolveOnly: true);
      expect(await store.read('scope', line), isNull);
      expect(repo.calls, [command]);
      expect(repo.resolved, [command, command]);
    });
  }
  test('correção aplicada por UUID não repete o resolvedor se a grade falhar', () async {
    final original = prepare(correction: true);
    final line = shortageContext().line;
    await store.write('scope', line, original);
    var fails = true;
    Future<void> reconnect() => StockShortageUseCase(
      inbox: inbox,
      store: store,
      repository: repo,
      newOperation: () => throw StateError('UUID inesperado'),
      review: (_, _, _) async {
        if (fails) throw StateError('conexão perdida');
      },
    ).recover(scope: 'scope', company: 1, login: 11, user: 1, sector: 0, current: () => true);
    await reconnect();
    expect((await store.read('scope', line))!.applied, isTrue);
    fails = false;
    repo.result = Failure(const StockShortageFailure('Serviço indisponível'));
    await reconnect();
    expect(await store.read('scope', line), isNull);
    expect(repo.calls, isEmpty);
    expect(repo.resolved, [original]);
  });
  test('should preserve a replacement when a previous UUID resolves late', () async {
    final line = shortageContext().line;
    final original = prepare();
    final replacement = prepare(correction: true);
    await store.write('scope', line, original);
    repo.onResolve = () => store.values['scope/${line.key}'] = replacement;
    final result = await useCase('scope', line, original, resolveOnly: true);
    expect(result.isError(), isTrue);
    expect(await store.read('scope', line), same(replacement));
    expect(repo.calls, isEmpty);
    expect(repo.resolved, [original]);
  });

  test('resolve o UUID de falta sem repetir o lançamento', () async {
    repo.result = Failure(const StockShortageFailure('Timeout', code: 'UNCONFIRMED'));
    final command = prepare();
    await useCase('server|1', shortageContext().line, command);
    final pending = await store.read('server|1', shortageContext().line);
    expect(pending, same(command));
    repo.result = Success(<String, dynamic>{});
    await useCase('server|1', shortageContext().line, pending!);
    expect(repo.calls, hasLength(1));
    expect(repo.resolved.single, same(command));
    expect(await store.read('server|1', shortageContext().line), isNull);
  });
  test('selo negativo encerra pendência e confirmação antiga não cria lançamento', () async {
    final line = shortageContext().line;
    final command = prepare();
    await store.write('server|1', line, command);
    repo.applied = false;
    for (var i = 0; i < 2; i++) {
      expect((await useCase('server|1', line, command, resolveOnly: true)).isError(), isTrue);
    }
    expect(repo.calls, isEmpty);
    expect(repo.resolved, hasLength(1));
    expect(await store.read('server|1', line), isNull);
  });
  test('should not emit when persistence fails', () async {
    store.failWrite = true;
    final result = await useCase('server|1', shortageContext().line, prepare());
    expect(result.isError(), isTrue);
    expect(repo.calls, isEmpty);
  });
  test('bloqueio antes de emitir remove apenas a pendência criada nesta tentativa', () async {
    final command = prepare();
    final line = shortageContext().line;
    repo.result = Failure(const StockShortageNotSent('bloqueio ERP'));
    expect((await useCase('server|1', line, command)).isError(), isTrue);
    expect(await store.hasPending('server|1', 1, 20), isFalse);
    await store.write('server|1', line, command);
    await useCase('server|1', line, command);
    expect(await store.read('server|1', line), same(command));
  });

  test('should release rejected revision and preserve other scope pending', () async {
    final line = shortageContext().line;
    await store.write('other|1', line, prepare());
    repo.result = Failure(const StockShortageFailure('Revisão mudou', code: '50092'));
    await useCase('server|1', line, prepare());
    expect(await store.read('server|1', line), isNull);
    expect(await store.read('other|1', line), isNotNull);
  });
}
