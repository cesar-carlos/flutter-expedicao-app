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
    show MemoryPendingStore, FakeShortageRepository, shortageContext;

class _Config extends Fake implements IAppConfigService {
  @override
  ApiConfig getApiConfig() => const ApiConfig(apiUrl: 'test', apiPort: 3001);
}

void main() {
  late FakeShortageRepository repo;
  late StockShortageViewModel vm;
  StockShortageViewModel createViewModel() => StockShortageViewModel(
    useCase: StockShortageUseCase(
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
    expect(find.text('Falta salva. Volte ao picking para atualizar os dados.'), findsOneWidget);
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
    expect(find.text('Verificar / reenviar operação'), findsOneWidget);
    expect(vm.pending, isNotNull);
    expect(vm.saved, isFalse);
  });
}
