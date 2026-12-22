import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/picking_state.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';

class PickingStateManager extends ChangeNotifier {
  PickingState _state = const PickingState({});

  PickingState get pickingState => _state;

  int get totalItems => _state.totalItems;

  int get completedItems => _state.completedItems;

  double get progress => _state.progress;

  bool get isComplete => _state.isComplete;

  StockShortageQuantity picked(String itemId) => _state.picked(itemId);

  num getPickedQuantity(String itemId) => _state.getPickedQuantity(itemId);

  bool isItemCompleted(String itemId) => _state.isItemCompleted(itemId);

  void initial(List<SeparateItemConsultationModel> items) {
    _state = PickingState.initial(items);
    notifyListeners();
  }

  void reviewedScan(SeparateItemConsultationModel item) {
    _state = _state.reviewedScan(item);
    notifyListeners();
  }

  void updateExact(String itemId, StockShortageQuantity value) {
    _state = _state.updateExact(itemId, value);
    notifyListeners();
  }

  void updateItemQuantity(String itemId, num quantity) {
    _state = _state.updateItemQuantity(itemId, quantity);
    notifyListeners();
  }

  void updateItemQuantityAndAddPending(String itemId, num quantityToAdd, DateTime timestamp) {
    final current = _state.picked(itemId);
    _state = _state
        .updateExact(itemId, current + StockShortageQuantity.parse(quantityToAdd.toString()))
        .addPendingOperation(itemId, quantityToAdd, timestamp);
    notifyListeners();
  }

  void addPendingOperation(String itemId, num quantity, DateTime timestamp) {
    _state = _state.addPendingOperation(itemId, quantity, timestamp);
    notifyListeners();
  }

  void updateOperationStatus(String itemId, DateTime timestamp, PendingOperationStatus status, {String? errorMessage}) {
    _state = _state.updateOperationStatus(itemId, timestamp, status, errorMessage: errorMessage);
    notifyListeners();
  }

  void clearSyncedOperations(String itemId) {
    _state = _state.clearSyncedOperations(itemId);
    notifyListeners();
  }

  void completeItem(String itemId) {
    _state = _state.completeItem(itemId);
    notifyListeners();
  }

  void revertQuantityAndMarkOperationFailed(
    String itemId,
    num quantityToRevert,
    DateTime timestamp,
    String? errorMessage,
  ) {
    final reverted = _state.picked(itemId).remainingAfter(StockShortageQuantity.parse(quantityToRevert.toString()));
    _state = _state
        .updateExact(itemId, reverted)
        .updateOperationStatus(itemId, timestamp, PendingOperationStatus.failed, errorMessage: errorMessage);
    notifyListeners();
  }
}
