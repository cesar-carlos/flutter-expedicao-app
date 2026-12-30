import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/domain/models/picking_state.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_coverage.dart';

import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';

void main() {
  group('PickingStateManager', () {
    SeparateItemConsultationModel buildItem({required String itemId, double qty = 10}) {
      return SeparateItemConsultationModel(
        codEmpresa: 1,
        codSepararEstoque: 100,
        item: itemId,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 100,
        codProduto: 1,
        nomeProduto: 'P',
        ativo: Situation.ativo,
        codTipoProduto: '1',
        codUnidadeMedida: 'UN',
        nomeUnidadeMedida: 'UN',
        codGrupoProduto: 1,
        nomeGrupoProduto: 'G',
        codLocalArmazenagem: 1,
        nomeLocaArmazenagem: 'L',
        quantidade: qty,
        quantidadeInterna: qty,
        quantidadeExterna: 0,
        quantidadeSeparacao: 0,
        unidadeMedidas: const [],
      );
    }

    test('preserva 14+4 na carga, na soma otimista e na reversão', () {
      final manager = PickingStateManager();
      final item = SeparateItemConsultationModel.fromJson({
        ...buildItem(itemId: 'A').toJson(),
        'Quantidade': '99999999999999.9999',
        'QuantidadeSeparacao': '99999999999999.9997',
        'QuantidadeFaltaEstoque': '0.0001',
      });
      manager.initial([item]);
      expect(manager.isComplete, isFalse);
      expect(manager.picked('A').wireValue, '99999999999999.9997');
      final ts = DateTime(2026);
      manager.updateItemQuantityAndAddPending('A', StockShortageQuantity.parse('0.0001'), ts);
      expect(manager.picked('A').wireValue, '99999999999999.9998');
      expect(manager.isComplete, isTrue);
      manager.revertQuantityAndMarkOperationFailed('A', StockShortageQuantity.parse('0.0001'), ts, 'falha');
      expect(manager.picked('A').wireValue, '99999999999999.9997');
      expect(manager.isComplete, isFalse);
    });

    test('saldo confirmado inclui a SP sincronizando e preserva somente a prévia da próxima', () {
      final manager = PickingStateManager();
      final item = buildItem(itemId: 'A');
      manager.initial([item, buildItem(itemId: 'B')]);
      final first = DateTime(2026);
      manager.updateItemQuantityAndAddPending('A', StockShortageQuantity.parse('1'), first);
      manager.updateOperationStatus('A', first, PendingOperationStatus.syncing);
      manager.updateItemQuantityAndAddPending('A', StockShortageQuantity.parse('0.0001'), DateTime(2027));
      manager.updateItemQuantityAndAddPending('B', StockShortageQuantity.parse('2'), first);
      final updated = item.copyWith(reviewed: StockShortageCoverage.fromValues('10', '7.9999', '2'));
      manager.reviewedScan(updated);
      expect(updated.exactPhysical.wireValue, '7.9999');
      expect(manager.picked('A').wireValue, '8.0000');
      expect(manager.isItemCompleted('A'), isTrue);
      expect(manager.pickingState.getItemState('A')!.pendingOperations, hasLength(2));
      expect(manager.picked('B').wireValue, '2.0000');
    });

    test('initial define totais e progresso', () {
      final manager = PickingStateManager();
      manager.initial([buildItem(itemId: 'A', qty: 5)]);

      expect(manager.totalItems, equals(1));
      expect(manager.completedItems, equals(0));
      expect(manager.progress, equals(0));
      expect(manager.isComplete, isFalse);
    });

    test('updateItemQuantity marca completo quando atinge total', () {
      final manager = PickingStateManager();
      manager.initial([buildItem(itemId: 'A', qty: 3)]);
      manager.updateItemQuantity('A', 3);

      expect(manager.isItemCompleted('A'), isTrue);
      expect(manager.completedItems, equals(1));
      expect(manager.isComplete, isTrue);
    });

    test('revertQuantityAndMarkOperationFailed reduz quantidade', () {
      final manager = PickingStateManager();
      manager.initial([buildItem(itemId: 'A', qty: 10)]);
      final ts = DateTime(2026, 1, 1);
      manager.updateItemQuantityAndAddPending('A', StockShortageQuantity.parse('4'), ts);

      manager.revertQuantityAndMarkOperationFailed('A', StockShortageQuantity.parse('4'), ts, 'erro');

      expect(manager.getPickedQuantity('A'), equals(0));
    });
  });
}
