import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_status.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/dialogs/progress_dialog.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_sheet.dart';
import 'package:data7_expedicao/ui/widgets/separation/product_filter_sheet.dart';
import 'package:data7_expedicao/ui/widgets/separation/situation_filter_dialog.dart';

void main() {
  for (final failure in [false, true]) {
    testWidgets('should submit exactly the displayed sector after loading (failure=$failure)', (tester) async {
      final saved = ExpeditionSectorStockModel(codSetorEstoque: 55, descricao: 'Depósito', ativo: Situation.ativo);
      final ready = ValueNotifier(!failure);
      addTearDown(ready.dispose);
      var attempts = 0;
      final applied = <ProductCriteria>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ValueListenableBuilder<bool>(
                    valueListenable: ready,
                    builder: (_, loaded, child) => ProductFilterSheet(
                      title: 'Filtros',
                      initial: (
                        codProduto: null,
                        nomeProduto: null,
                        codigoBarras: null,
                        enderecoDescricao: null,
                        situacao: null,
                        setorEstoque: saved,
                      ),
                      active: true,
                      loading: false,
                      availableSectors: loaded && failure ? [saved] : [],
                      loadSectors: loaded
                          ? null
                          : () async {
                              if (++attempts == 1) return;
                              ready.value = true;
                            },
                      situacaoFilterOptions: const [],
                      onApply: (f) async {
                        applied.add(f);
                      },
                      onClear: () async {},
                    ),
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
      if (failure) {
        expect(find.text('Todos os setores'), findsNothing);
        expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
        await tester.ensureVisible(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tentar novamente'));
        await tester.pumpAndSettle();
        expect(attempts, 2);
      }
      final label = find.text(failure ? 'Depósito' : 'Todos os setores').first;
      await tester.ensureVisible(label);
      await tester.pumpAndSettle();
      expect(label.hitTestable(), findsOneWidget);
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();
      expect(applied.single.setorEstoque, failure ? saved : null);
    });
  }

  testWidgets('should keep filter actions reachable above the keyboard on a small screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(size: Size(360, 640), viewInsets: EdgeInsets.only(bottom: 320)),
            child: FilterSheet(
              title: 'Filtros de Produtos Pendentes',
              active: true,
              loading: false,
              maxHeight: 512,
              spacing: 24,
              onApply: () {},
              onClear: () {},
              child: const SizedBox(height: 400),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final apply = find.text('Aplicar Filtros');
    await tester.ensureVisible(apply);
    await tester.pump();
    expect(apply.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(apply).dy, lessThanOrEqualTo(320));
  });
  testWidgets('should wrap the progress message with large type on a narrow display', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.5)),
          child: ProgressDialog('Finalizando carrinho...'),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Finalizando carrinho...'), findsOneWidget);
  });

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
      if (pending) {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
      }
      final sector = ExpeditionSectorStockModel(
        codSetorEstoque: 2,
        descricao: pending ? 'Setor de estoque com descrição longa para coletores estreitos' : 'Estoque',
        ativo: Situation.ativo,
      );
      final results = <ProductCriteria>[];
      final response = Completer<void>();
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
                      await response.future;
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
      expect(find.byType(ProductFilterSheet), findsNothing);
      if (pending) {
        response.completeError(StateError('Falha depois de fechar'));
      } else {
        response.complete();
      }
      await tester.pump();
      expect(tester.takeException(), isNull);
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
