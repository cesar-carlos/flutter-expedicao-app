import 'package:material_ui/material_ui.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/separate_item_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/widgets/next_item_card.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/widgets/quantity_selector_card.dart';

void main() {
  testWidgets('digitação mantém os 14 inteiros e quatro casas decimais', (tester) async {
    final controller = TextEditingController(text: '1');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuantitySelectorCard(controller: controller, focusNode: focus),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '99999999999999,9999');
    expect(controller.text, '99999999999999,9999');
    await tester.enterText(find.byType(TextField), '99999999999999,99999');
    expect(controller.text, '99999999999999,9999');
  });
  for (final shortage in [0.0, 3.0, 3.5]) {
    testWidgets('exibe previsão e saldo físicos descontando falta $shortage', (tester) async {
      final item = SeparateItemConsultationModel(
        codEmpresa: 1,
        codSepararEstoque: 1,
        item: '1',
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 1,
        codProduto: 1,
        nomeProduto: 'Produto',
        ativo: Situation.ativo,
        codTipoProduto: 'P',
        codUnidadeMedida: 'UN',
        nomeUnidadeMedida: 'Unidade',
        codGrupoProduto: 1,
        nomeGrupoProduto: 'Grupo',
        codLocalArmazenagem: 1,
        nomeLocaArmazenagem: 'Local',
        quantidade: 10,
        quantidadeInterna: 10,
        quantidadeExterna: 0,
        quantidadeSeparacao: 0,
        quantidadeFaltaEstoque: shortage,
        unidadeMedidas: [],
      );
      if (shortage == 0) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SeparateItemCard(item: item.copyWith(quantidade: 2.0001, quantidadeSeparacao: 1.9999)),
            ),
          ),
        );
        for (final value in ['2,0001', '1,9999', '0,0002']) {
          expect(find.text(value), findsOneWidget);
        }
      }
      final vm = _PickingViewModel(item);
      final controller = TextEditingController(text: '1');
      final focus = FocusNode();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                NextItemCard(
                  nextItem: item,
                  completedCount: 0,
                  totalCount: 1,
                  userSectorCode: null,
                  pickedQuantity: 5,
                  itemState: null,
                  hasItemsForUserSector: true,
                ),
                QuantitySelectorCard(controller: controller, focusNode: focus, viewModel: vm),
              ],
            ),
          ),
        ),
      );
      final expected = switch (shortage) {
        3.0 => '7,0000',
        3.5 => '6,5000',
        _ => '10,0000',
      };
      final remaining = switch (shortage) {
        3.0 => '2,0000',
        3.5 => '1,5000',
        _ => '5,0000',
      };
      expect(find.text('5/$expected'), findsOneWidget);
      expect(find.text('Quantidade restante a separar: $remaining'), findsOneWidget);
      expect(controller.text, '1');
      await tester.enterText(find.byType(TextField), '0,0125');
      expect(controller.text, '0,0125');
      await tester.enterText(find.byType(TextField), '9');
      expect(controller.text, switch (shortage) {
        3.0 => '2',
        3.5 => '1,5',
        _ => '5',
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      focus.dispose();
    });
  }
}

class _PickingViewModel extends Fake implements CardPickingViewModel {
  _PickingViewModel(this.nextItem);
  @override
  final SeparateItemConsultationModel nextItem;
  @override
  StockShortageQuantity picked(String itemId) => StockShortageQuantity.parse('5');
  @override
  int getPickedQuantity(String itemId) => 5;
  @override
  StockShortageQuantity get maxQuantityForNextItem => nextItem.physicalTarget.remainingAfter(picked(nextItem.item));
}
