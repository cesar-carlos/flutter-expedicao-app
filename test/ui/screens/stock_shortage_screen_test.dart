import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'dart:async';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';
import 'package:data7_expedicao/presentation/viewmodels/stock_shortage_viewmodel.dart';
import 'package:data7_expedicao/ui/screens/stock_shortage_screen.dart';
import '../../support/fake_user_session_service.dart';
import '../../domain/usecases/stock_shortage/stock_shortage_use_case_test.dart'
    show MemoryInbox, MemoryPendingStore, FakeShortageRepository, shortageContext;

class _DelayedSession extends FakeUserSessionService {
  final waiting = Completer<AppUser?>();
  int reads = 0;
  @override
  Future<AppUser?> loadUserSession() => ++reads == 1 ? super.loadUserSession() : waiting.future;
}

class _Config extends Fake implements IAppConfigService {
  @override
  ApiConfig getApiConfig() => const ApiConfig(apiUrl: 'test', apiPort: 3001);
}

class Late extends FakeShortageRepository {
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<Result<Map<String, dynamic>>> execute(StockShortageCommand command) async {
    started.complete();
    await release.future;
    return Success(<String, dynamic>{});
  }
}

void main() {
  testWidgets('aviso F9 mostra decisão e some ao mudar de operador', (tester) async {
    final auth = ValueNotifier<int>(1);
    final events = StreamController<RecoveryNotice>();
    addTearDown(events.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShortageRecoveryNotices(results: events.stream, auth: auth, socket: auth),
        ),
      ),
    );
    for (final applied in [true, false]) {
      final notice = RecoveryNotice(
        '$applied',
        shortageContext().line,
        applied ? RecoveryOutcome.shortageApplied : RecoveryOutcome.shortageSealed,
        () => auth.value == 1,
        () async {},
      );
      events
        ..add(notice)
        ..add(notice);
    }
    await tester.pumpAndSettle();
    expect(find.text('F9 aplicado'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    expect(find.text('F9 não aplicado'), findsOneWidget);
    auth.value = 2;
    await tester.pumpAndSettle();
    expect(find.text('F9 não aplicado'), findsNothing);
  });
  test("resposta F9 após troca de operador não confirma a falta", () async {
    final repo = Late()..contextValue = shortageContext();
    final store = MemoryPendingStore();
    final active = ActiveSeparations();
    final vm = StockShortageViewModel(
      active: active,
      useCase: StockShortageUseCase(
        inbox: MemoryInbox(),
        review: (_, _, _) async {},
        beginEdit: active.beginEdit,
        repository: repo,
        store: store,
        newOperation: () => '20000000-0000-4000-8000-000000000001',
      ),
      users: FakeUserSessionService(),
      config: _Config(),
      session: () => 'session',
    );
    final line = shortageContext().line;
    await vm.load(line, correction: false);
    final save = vm.save(
      line,
      input: '2',
      reason: 'Falta teste',
      selection: {'CodCarrinho': 5, 'CodCarrinhoPercurso': 6, 'ItemCarrinhoPercurso': '00001'},
    );
    await repo.started.future.timeout(Duration(seconds: 2));
    active.clear();
    repo.release.complete();
    await save;
    expect(store.values, hasLength(1));
    expect(vm.saved, isFalse);
  });

  test('saldo remoto invalida apenas o F9 da empresa e separação afetadas', () async {
    final active = ActiveSeparations();
    final repo = FakeShortageRepository()..contextValue = shortageContext();
    final vm = StockShortageViewModel(
      active: active,
      useCase: StockShortageUseCase(
        inbox: MemoryInbox(),
        review: (_, _, _) async {},
        repository: repo,
        store: MemoryPendingStore(),
        newOperation: () => 'unused',
      ),
      users: FakeUserSessionService(),
      config: _Config(),
      session: () => 'session',
    );
    final line = shortageContext().line;
    await vm.load(line, correction: false);
    active.balanceChanged(2, 20);
    active.balanceChanged(1, 21);
    expect(vm.context, isNotNull);
    active.balanceChanged(1, 20);
    expect(vm.context, isNull);
    await vm.save(line, input: '1', reason: 'Teste', selection: {});
    expect(repo.calls, isEmpty);
    await vm.load(line, correction: false);
    expect(vm.context, isNotNull);
    vm.dispose();
  });

  late FakeShortageRepository repo;
  late StockShortageViewModel vm;
  StockShortageViewModel createViewModel() => StockShortageViewModel(
    useCase: StockShortageUseCase(
      inbox: MemoryInbox(),
      review: (_, _, _) async {},
      repository: repo,
      store: MemoryPendingStore(),
      newOperation: () => '20000000-0000-4000-8000-000000000001',
    ),
    users: FakeUserSessionService(),
    config: _Config(),
    session: () => 'session',
  );
  setUp(() {
    repo = FakeShortageRepository()..contextValue = shortageContext();
    vm = createViewModel();
  });
  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StockShortageScreen(
          viewModel: vm,
          line: shortageContext().line,
          selection: const {'CodCarrinho': 5, 'CodCarrinhoPercurso': 6, 'ItemCarrinhoPercurso': '00001'},
          correction: false,
          productName: 'Produto teste',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final scenario in ['login diferente', 'setor diferente', 'legado', 'original']) {
    test('pendência de falta após reabrir com $scenario', () async {
      final line = shortageContext().line;
      final store = vm.useCase.store;
      final prior = StockShortageCommand(
        'separacao.falta.registro',
        {
          ...line.fields,
          'CodUsuario': 1,
          'CodSetorEstoqueUsuario': scenario == 'setor diferente' ? 7 : 0,
          'SessionId': 'anterior',
          'Operacao': '20000000-0000-4000-8000-000000000001',
          'Total': '3.0000',
        },
        loginId: scenario == 'legado'
            ? null
            : scenario == 'login diferente'
            ? 9
            : 1,
      );
      const scope = 'http://test:3001|1';
      await store.write(scope, line, prior);
      await vm.load(line, correction: false);
      expect(repo.calls, isEmpty);
      expect(vm.pending, scenario == 'original' ? same(prior) : isNull);
      await vm.save(line, input: '3', reason: 'falta', selection: const {});
      if (scenario == 'original') {
        expect(repo.calls, isEmpty);
        expect(repo.resolved.single, same(prior));
        expect(await store.read(scope, line), isNull);
      } else {
        expect(vm.saved, isFalse);
        expect(repo.calls, isEmpty);
        expect(await store.read(scope, line), same(prior));
      }
    });
  }

  for (final scenario in ['bloqueio', 'reconexão', 'outro login', 'descarte']) {
    test('falta interrompida por $scenario durante a identificação não cria pendência nem envia', () async {
      final session = _DelayedSession();
      const row = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 20,
        'Situacao': 'SEPARANDO',
        'Bloqueado': false,
        'SegundosRestantes': 0,
      };
      final active = ActiveSeparations()
        ..enableLock((_, _) async => CancellationStatus.parse(row), (_, _) {}, (_, _) {});
      final lock = active.lock!..connection(true);
      final store = MemoryPendingStore();
      final model = StockShortageViewModel(
        useCase: StockShortageUseCase(
          inbox: MemoryInbox(),
          review: (_, _, _) async {},
          repository: repo,
          store: store,
          beginEdit: active.beginEdit,
          newOperation: () => '20000000-0000-4000-8000-000000000001',
        ),
        users: session,
        config: _Config(),
        session: () => 'session',
      );
      final line = shortageContext().line;
      await model.load(line, correction: false);
      expect(model.context, isNotNull);
      final saving = model.save(
        line,
        input: '3',
        reason: 'Falta',
        selection: const {'CodCarrinho': 5, 'CodCarrinhoPercurso': 6, 'ItemCarrinhoPercurso': '00001'},
      );
      var user = FakeUserSessionService.defaultLoggedInAppUser();
      switch (scenario) {
        case 'bloqueio':
          lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
          await lock.refresh(1, 20);
        case 'reconexão':
          active.suspendEditors();
          active.verified(1, 20);
        case 'outro login':
          user = user.copyWith(codLoginApp: user.codLoginApp + 1);
        case 'descarte':
          model.dispose();
      }
      session.waiting.complete(user);
      await saving;
      expect(repo.calls, isEmpty);
      expect(store.values, isEmpty);
      expect(model.saved, isFalse);
      if (scenario != 'descarte') {
        expect(model.error, isNotEmpty);
        expect(model.context, isNull);
        if (scenario == 'bloqueio') {
          await model.load(line, correction: false);
          expect(model.context, isNotNull);
          expect(repo.calls, isEmpty);
        }
        model.dispose();
      }
    });
  }

  testWidgets('restaura observação salva ao reabrir e permite corrigir o texto', (tester) async {
    await mount(tester);
    const original = 'Não encontrado na prateleira\nContagem conferida';
    await tester.enterText(find.byType(TextFormField).at(1), original);
    await tester.ensureVisible(find.text('Registrar falta'));
    await tester.tap(find.text('Registrar falta'));
    await tester.pumpAndSettle();
    expect(repo.calls.single.payload['Motivo'], original);
    await tester.pumpWidget(const SizedBox.shrink());
    repo.contextValue = shortageContext(correction: true, reason: repo.calls.single.payload['Motivo'] as String);
    vm = createViewModel();
    await mount(tester);
    expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).controller.text, original);
    const edited = 'Quantidade revisada';
    await tester.enterText(find.byType(TextFormField).at(1), edited);
    await tester.ensureVisible(find.text('Salvar alteração'));
    await tester.tap(find.text('Salvar alteração'));
    await tester.pumpAndSettle();
    expect(repo.calls.last.payload['Motivo'], edited);
    expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).controller.text, edited);
    await tester.pumpWidget(const SizedBox.shrink());
    repo.contextValue = shortageContext(correction: true, reason: edited);
    vm = createViewModel();
    await mount(tester);
    expect(tester.widget<EditableText>(find.byType(EditableText).at(1)).controller.text, edited);
  });

  testWidgets('should prefill remaining quantity without sending a registration', (tester) async {
    await mount(tester);
    expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, '3,0000');
    expect(repo.calls, isEmpty);
    await tester.ensureVisible(find.text('Registrar falta'));
    await tester.tap(find.text('Registrar falta'));
    await tester.pump();
    expect(find.text('Informe o motivo.'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('should require quantity and reason before sending', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextFormField).first, '');
    await tester.ensureVisible(find.text('Registrar falta'));
    await tester.tap(find.text('Registrar falta'));
    await tester.pump();
    expect(find.text('Informe o total não encontrado.'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });
  testWidgets('should load correction when server reports an existing occurrence', (tester) async {
    repo.contextValue = shortageContext(correction: true);
    repo.registrationContextResult = Failure(const StockShortageFailure('Linha já possui ocorrência.', code: '50090'));
    await mount(tester);
    expect(repo.contextModes, [false, true]);
    expect(find.text('Alterar falta de estoque'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, '2,0000');
    expect(find.text('2,0000', skipOffstage: true).evaluate().where((element) => element.widget is Text), hasLength(1));
    expect(find.text('2.0000'), findsNothing);
    expect(repo.calls, isEmpty);
  });
  testWidgets('should preserve business refusal without attempting correction for another 50090', (tester) async {
    repo.registrationContextResult = Failure(const StockShortageFailure('Setor não autorizado.', code: '50090'));
    await mount(tester);
    expect(repo.contextModes, [false]);
    expect(vm.error, contains('Setor não autorizado'));
    expect(repo.calls, isEmpty);
  });
  testWidgets('should show saved state without sending a duplicate', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '3');
    await tester.enterText(find.byType(TextFormField).at(1), 'Contagem realizada');
    await tester.ensureVisible(find.text('Registrar falta'));
    await tester.tap(find.text('Registrar falta'));
    await tester.pumpAndSettle();
    expect(find.text('Falta aplicada. Saldos e carrinho conferidos.'), findsOneWidget);
    expect(repo.calls, hasLength(1));
  });
  testWidgets('should expose pending operation instead of claiming rollback on timeout', (tester) async {
    repo.result = Failure(DataFailure(message: 'Tempo limite excedido'));
    await mount(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '3');
    await tester.enterText(find.byType(TextFormField).at(1), 'Contagem realizada');
    await tester.ensureVisible(find.text('Registrar falta'));
    await tester.tap(find.text('Registrar falta'));
    await tester.pumpAndSettle();
    expect(find.text('Verificar operação'), findsOneWidget);
    expect(vm.pending, isNotNull);
    expect(vm.saved, isFalse);
  });
}
