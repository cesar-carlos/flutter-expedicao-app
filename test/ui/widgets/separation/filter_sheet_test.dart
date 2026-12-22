import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_status.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_sheet.dart';
import 'package:data7_expedicao/ui/widgets/separation/product_filter_sheet.dart';
import 'package:data7_expedicao/ui/widgets/separation/situation_filter_dialog.dart';

void main() {
  testWidgets('should disable clear and apply when filters are loading', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FilterSheet(
            title: 'Filtros',
            active: true,
            loading: true,
            onClear: () => fail('clear'),
            onApply: () => fail('apply'),
            child: const Text('Campos'),
          ),
        ),
      ),
    );
    expect(find.text('Ativos'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
  for (final pending in [true, false]) {
    testWidgets('should retain the selected sector and trim inputs when applying product filters (pending=$pending)', (
      tester,
    ) async {
      final sector = ExpeditionSectorStockModel(codSetorEstoque: 2, descricao: 'Estoque', ativo: Situation.ativo);
      final results = <ProductCriteria>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ProductFilterSheet(
                    title: 'Filtros',
                    initial: (
                      codProduto: '12',
                      nomeProduto: null,
                      codigoBarras: null,
                      enderecoDescricao: null,
                      situacao: SeparationItemStatus.pendente,
                      setorEstoque: sector.copyWith(),
                    ),
                    active: true,
                    loading: false,
                    availableSectors: [sector],
                    situacaoFilterOptions: const [SeparationItemStatus.pendente],
                    maxHeight: pending ? 480 : null,
                    spacing: pending ? 24 : 16,
                    onApply: (filters) async {
                      results.add(filters);
                    },
                    onClear: () async => fail('clear'),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, ' 42 ');
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();
      expect(results.single.codProduto, '42');
      expect(results.single.nomeProduto, isNull);
      expect(results.single.situacao, SeparationItemStatus.pendente);
      expect(results.single.setorEstoque, same(sector));
      expect(find.text('Abrir'), findsOneWidget);
    });
  }
  testWidgets('should retain original situation codes until selection is applied', (tester) async {
    final selected = [ExpeditionSituation.separando.code];
    List<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<List<String>>(
                  context: context,
                  builder: (_) => SituationFilterDialog(
                    situacoes: const [ExpeditionSituation.separando],
                    selectedSituacoes: selected,
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    for (final button in ['Cancelar', 'Aplicar']) {
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpar Todas'));
      await tester.pump();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(selected, [ExpeditionSituation.separando.code]);
      expect(result, button == 'Cancelar' ? isNull : isEmpty);
    }
  });
}
