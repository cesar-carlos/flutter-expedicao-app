import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_cancel_confirmation_dialog.dart';

void main() {
  for (final count in [0, 2]) {
    testWidgets('mostra exatamente $count faltas antes de confirmar em tela pequena', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var confirmed = false;
      final marks = <VerifiedShortage>[
        for (var i = 0; i < count; i++)
          (
            row: SeparationItemModel.fromJson({
              'CodProduto': 100 + i,
              'Item': '0000$i',
              'CodUnidadeMedida': 'UN',
              'DataSeparacao': '2026-12-12',
            }),
            version: '0x000000000000000$i',
            total: StockShortageQuantity.parse('${i + 1}.1250'),
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CartCancelConfirmationDialog(
              marks: marks,
              codCarrinho: 3,
              nomeCarrinho: 'Carrinho 3',
              situacaoDescription: 'Separando',
              onKeep: () {},
              onConfirm: () {
                confirmed = true;
              },
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(confirmed, isFalse);
      if (count == 0) {
        expect(find.text('Nenhuma falta neste estágio.'), findsOneWidget);
      } else {
        expect(find.textContaining('1,1250 UN'), findsOneWidget);
        expect(find.textContaining('2,1250 UN'), findsOneWidget);
      }
      await tester.tap(find.text('Sim, cancelar'));
      expect(confirmed, isTrue);
    });
  }
}
