import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_add_item_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_pending_operations_tracker.dart';

import '../../../mocks/user_system_model_mock.dart';

class _Scan extends Fake implements AddItemSeparationUseCase {
  final response = Completer<Result<AddItemSeparationSuccess>>();
  int calls = 0;
  @override
  Future<Result<AddItemSeparationSuccess>> call(AddItemSeparationParams params, {UserSystemModel? userSystem}) {
    calls++;
    return response.future;
  }
}

void main() {
  for (final code in ['50092', 'SCAN_UNCONFIRMED']) {
    test('should stop queued scans on the same line after $code', () async {
      final scan = _Scan();
      final tracker = PickingPendingOperationsTracker();
      final state = PickingStateManager();
      addTearDown(state.dispose);
      var blocked = false;
      final errors = <String>[];
      final coordinator = PickingAddItemCoordinator(
        requiresReload: () => blocked,
        onConflict: (_) {
          blocked = true;
        },
        addItemSeparationUseCase: scan,
        stateManager: state,
        pendingOperations: tracker,
        isDisposed: () => false,
        notifyListeners: () {},
        scheduleQueuedResync: () {},
        notifyOperationError: (_, message) => errors.add(message),
      );
      final params = AddItemSeparationParams(
        codEmpresa: 1,
        codSepararEstoque: 100,
        sessionId: 'abcd12345678',
        codCarrinhoPercurso: 200,
        itemCarrinhoPercurso: '00001',
        itemSepararEstoque: '00002',
        codSeparador: 1,
        nomeSeparador: 'Teste',
        codProduto: 42,
        codUnidadeMedida: 'UN',
        quantidade: 1,
      );
      final user = createDefaultTestUserSystem();
      final pending = [
        for (final second in [1, 2])
          coordinator.executeAsyncAddItem(
            params,
            user,
            '00002',
            StockShortageQuantity.one,
            DateTime(2026, 1, 1, 0, 0, second),
          ),
      ];
      expect(scan.calls, 1);
      scan.response.complete(Failure(DataFailure(message: 'Confira o carrinho', code: code)));
      await Future.wait(pending);
      expect(blocked, isTrue);
      expect(scan.calls, 1);
      expect(tracker.isEmpty, isTrue);
      expect(errors, hasLength(2));
    });
  }
}
