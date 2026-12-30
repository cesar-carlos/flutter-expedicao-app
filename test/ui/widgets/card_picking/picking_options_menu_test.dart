import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/picking_options_menu.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/stock_shortage_action.dart';

import 'package:data7_expedicao/presentation/viewmodels/stock_shortage_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/stock_shortage_button.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/separate_item_card.dart';

void main() {
  testWidgets('should preserve four decimals in the F9 action and show the remaining balance', (tester) async {
    final item = SeparateItemConsultationModel.fromJson({
      'Quantidade': '99999999999999.9999',
      'QuantidadeSeparacao': '0.0001',
      'QuantidadeFaltaEstoque': '99999999999999.9998',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StockShortageButton(item: item, viewModel: _PickingViewModel()),
        ),
      ),
    );
    expect(find.text('Alterar falta (99999999999999,9998)'), findsOneWidget);
    expect(find.textContaining('Restante: 0,0000'), findsOneWidget);
    final mixed = SeparateItemConsultationModel.fromJson({
      'Quantidade': '10.0000',
      'QuantidadeSeparacao': '7.0000',
      'QuantidadeFaltaEstoque': '3.0000',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SeparateItemCard(item: mixed)),
      ),
    );
    expect(find.text('0,0000'), findsOneWidget);
    expect(find.text('7,0000'), findsOneWidget);
    expect(find.text('Falta de estoque: 3,0000'), findsOneWidget);
    expect(find.text('Com falta'), findsOneWidget);
  });

  for (final (correction, outcome) in [
    (false, StockShortageResult.applied),
    (true, StockShortageResult.applied),
    (true, StockShortageResult.removed),
  ]) {
    testWidgets(
      'should open shortage from options and refresh on return when correction is $correction and result is $outcome',
      (tester) async {
        final vm = _PickingViewModel();
        final action = StockShortageAction(item: _Item(correction), viewModel: vm);
        Map<String, dynamic>? received;
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Scaffold(
                appBar: AppBar(
                  actions: [
                    PickingOptionsMenu(
                      shortageLabel: action.label,
                      shortageEnabled: action.enabled,
                      onSelected: (value) {
                        if (value == 'stock_shortage') action.open(context);
                      },
                    ),
                  ],
                ),
              ),
            ),
            GoRoute(
              path: '/home/stock-shortage',
              builder: (context, state) {
                received = state.extra! as Map<String, dynamic>;
                return Scaffold(
                  body: TextButton(onPressed: () => context.pop(outcome), child: const Text('Confirmar falta')),
                );
              },
            ),
          ],
        );
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        expect(find.text(action.label), findsNothing);

        await tester.tap(find.byTooltip('Mais opções'));
        await tester.pumpAndSettle();
        expect(find.text('Produtos Pendentes'), findsOneWidget);
        expect(find.text('Produtos Separados'), findsOneWidget);
        await tester.tap(find.text(action.label));
        await tester.pumpAndSettle();

        expect(received, {
          'company': 1,
          'separation': 10,
          'item': '00002',
          'cart': 5,
          'route': 6,
          'stage': '00001',
          'correction': correction,
          'name': 'Produto teste',
        });
        expect(vm.isShortageScreenOpen, isTrue);
        await tester.tap(find.text('Confirmar falta'));
        await tester.pumpAndSettle();
        expect(vm.refreshCount, 1);
        expect(vm.isShortageScreenOpen, isFalse);
        expect(
          find.text(
            outcome == StockShortageResult.removed
                ? 'Marca removida e dados atualizados.'
                : 'Falta salva e dados atualizados.',
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      },
    );
  }

  testWidgets('should disable shortage while keeping other options available', (tester) async {
    final selections = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              PickingOptionsMenu(shortageLabel: 'Informar falta', shortageEnabled: false, onSelected: selections.add),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Mais opções'));
    await tester.pumpAndSettle();
    final entry = tester.widget<PopupMenuItem<String>>(
      find.ancestor(of: find.text('Informar falta'), matching: find.byType(PopupMenuItem<String>)),
    );
    expect(entry.enabled, isFalse);
    await tester.tap(find.text('Produtos Pendentes'));
    await tester.pumpAndSettle();
    expect(selections, ['pending']);
  });

  test('should prevent shortage action without an item or during pending operations', () {
    final vm = _PickingViewModel();
    expect(StockShortageAction(item: null, viewModel: vm).enabled, isFalse);
    final action = StockShortageAction(item: _Item(false), viewModel: vm);
    expect(action.enabled, isTrue);
    vm.pending = true;
    expect(action.enabled, isFalse);
    vm.pending = false;
    vm.setShortageScreenOpen(true);
    expect(action.enabled, isFalse);
  });
}

class _Item extends Fake implements SeparateItemConsultationModel {
  _Item(this.correction);
  final bool correction;
  @override
  StockShortageQuantity get exactShortage => StockShortageQuantity.parse(correction ? '2' : '0');
  @override
  int get codEmpresa => 1;
  @override
  int get codSepararEstoque => 10;
  @override
  String get item => '00002';
  @override
  String get nomeProduto => 'Produto teste';
}

class _Cart extends Fake implements ExpeditionCartRouteInternshipConsultationModel {
  @override
  int get codCarrinho => 5;
  @override
  int get codCarrinhoPercurso => 6;
  @override
  String get item => '00001';
}

class _PickingViewModel extends Fake implements CardPickingViewModel {
  bool pending = false;
  bool opened = false;
  int refreshCount = 0;
  @override
  ExpeditionCartRouteInternshipConsultationModel get cart => _Cart();
  @override
  bool get isCartInSeparationStatus => true;
  @override
  bool get isLoading => false;
  @override
  bool get hasError => false;
  @override
  bool get isSavingCart => false;
  @override
  bool get isShortageScreenOpen => opened;
  @override
  bool get hasPendingOperations => pending;
  @override
  void setShortageScreenOpen(bool value) => opened = value;
  @override
  Future<void> refresh() async {
    refreshCount++;
  }
}
