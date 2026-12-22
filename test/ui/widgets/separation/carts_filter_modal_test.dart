import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/filter/carts_filters_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_items_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/carts_filter_modal.dart';

class _Carts extends Fake with ChangeNotifier implements SeparationItemsViewModel {
  @override
  final CartsFiltersModel cartsFilters = CartsFiltersModel.fromJson({
    'situacoes': ['SE'],
  });
  @override
  bool get hasActiveCartsFilters => true;
  @override
  bool isLoading = false;
  @override
  bool isLoadingCarts = false;
  int clears = 0;
  final applied = <CartsFiltersModel>[];
  @override
  Future<void> clearCartsFilters() async {
    clears++;
  }

  @override
  Future<void> applyCartsFilters(CartsFiltersModel f) async {
    applied.add(f);
  }

  void setLoading(bool value) {
    isLoadingCarts = value;
    notifyListeners();
  }
}

void main() {
  late _Carts vm;
  late GlobalKey<NavigatorState> nav;
  Future<void> open(WidgetTester tester) async {
    vm = _Carts();
    addTearDown(vm.dispose);
    nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('base')),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          body: TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: ctx,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => CartsFilterModal(viewModel: vm),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  VoidCallback? submit(WidgetTester tester) => tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed;

  testWidgets('should clear restored fixed-length situations without changing the original filters', (tester) async {
    await open(tester);
    await tester.tap(find.text('Limpar Filtros'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(vm.clears, 1);
    expect(vm.cartsFilters.situacoes, ['SE']);
    expect(find.text('open'), findsOneWidget);
  });
  testWidgets('should guard both actions before and after the cart loading frame', (tester) async {
    await open(tester);
    final apply = submit(tester)!;
    final clear = tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed!;
    vm.setLoading(true);
    apply();
    clear();
    await tester.pump();
    expect(submit(tester), isNull);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
    expect(vm.applied, isEmpty);
    expect(vm.clears, 0);
    vm.setLoading(false);
    await tester.pumpAndSettle();
    expect(submit(tester), isNotNull);
  });
  testWidgets('should ignore an obscured submission and close only the sheet on a double tap', (tester) async {
    await open(tester);
    final apply = submit(tester)!;
    showDialog<void>(
      context: nav.currentState!.overlay!.context,
      builder: (_) => const AlertDialog(title: Text('Aviso')),
    );
    await tester.pumpAndSettle();
    apply();
    expect(vm.applied, isEmpty);
    expect(find.text('Aviso'), findsOneWidget);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    apply();
    apply();
    await tester.pumpAndSettle();
    expect(vm.applied.single.situacoes, ['SE']);
    expect(vm.applied.single.carrinhoAgrupador, isNull);
    expect(find.text('open'), findsOneWidget);
  });
}
