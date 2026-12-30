import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';

/// Estado de operação pendente
enum PendingOperationStatus { pending, syncing, synced, failed }

/// Operação pendente de adição de item
class PendingOperation {
  final String itemId;
  final StockShortageQuantity quantity;
  final DateTime timestamp;
  final PendingOperationStatus status;
  final String? errorMessage;

  const PendingOperation({
    required this.itemId,
    required this.quantity,
    required this.timestamp,
    required this.status,
    this.errorMessage,
  });

  PendingOperation copyWith({
    String? itemId,
    StockShortageQuantity? quantity,
    DateTime? timestamp,
    PendingOperationStatus? status,
    String? errorMessage,
  }) {
    return PendingOperation(
      itemId: itemId ?? this.itemId,
      quantity: quantity ?? this.quantity,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Modelo de estado para um item de picking
class PickingItemState {
  final String itemId;
  final StockShortageQuantity pickedQuantity;
  final bool isCompleted;
  final StockShortageQuantity totalQuantity;
  final List<PendingOperation> pendingOperations;

  const PickingItemState({
    required this.itemId,
    required this.pickedQuantity,
    required this.isCompleted,
    required this.totalQuantity,
    this.pendingOperations = const [],
  });

  /// Verifica se há operações realmente em andamento de sincronização.
  ///
  /// Conta apenas `pending`/`syncing`: operações `failed` já tiveram a
  /// quantidade revertida e `synced` já foram persistidas, então nenhuma
  /// das duas deve bloquear o salvamento do carrinho.
  bool get hasPendingSync => pendingOperations.any(
    (op) => op.status == PendingOperationStatus.pending || op.status == PendingOperationStatus.syncing,
  );

  PickingItemState copyWith({
    String? itemId,
    StockShortageQuantity? pickedQuantity,
    bool? isCompleted,
    StockShortageQuantity? totalQuantity,
    List<PendingOperation>? pendingOperations,
  }) {
    return PickingItemState(
      itemId: itemId ?? this.itemId,
      pickedQuantity: pickedQuantity ?? this.pickedQuantity,
      isCompleted: isCompleted ?? this.isCompleted,
      totalQuantity: totalQuantity ?? this.totalQuantity,
      pendingOperations: pendingOperations ?? this.pendingOperations,
    );
  }

  /// Atualiza a quantidade separada e recalcula se está completo
  PickingItemState updateQuantity(StockShortageQuantity newQuantity) {
    return copyWith(pickedQuantity: newQuantity, isCompleted: newQuantity.compareTo(totalQuantity) >= 0);
  }

  /// Marca o item como completo com a quantidade total
  PickingItemState markAsCompleted() {
    return copyWith(pickedQuantity: totalQuantity, isCompleted: true);
  }

  /// Adiciona uma nova operação pendente
  PickingItemState addPendingOperation(StockShortageQuantity quantity, DateTime timestamp) {
    final newOperation = PendingOperation(
      itemId: itemId,
      quantity: quantity,
      timestamp: timestamp,
      status: PendingOperationStatus.pending,
    );

    final updatedOperations = List<PendingOperation>.from(pendingOperations)..add(newOperation);
    return copyWith(pendingOperations: updatedOperations);
  }

  /// Atualiza o status de uma operação pendente específica
  PickingItemState updateOperationStatus(DateTime timestamp, PendingOperationStatus status, {String? errorMessage}) {
    final updatedOperations = pendingOperations.map((op) {
      if (op.timestamp == timestamp) {
        return op.copyWith(status: status, errorMessage: errorMessage);
      }
      return op;
    }).toList();

    return copyWith(pendingOperations: updatedOperations);
  }

  /// Remove operações que foram sincronizadas com sucesso
  PickingItemState clearSyncedOperations() {
    final filteredOperations = pendingOperations.where((op) => op.status != PendingOperationStatus.synced).toList();
    return copyWith(pendingOperations: filteredOperations);
  }
}

/// Estado consolidado do picking
class PickingState {
  final Map<String, PickingItemState> _itemStates;

  const PickingState(this._itemStates);

  /// Cria estado inicial baseado nos itens
  factory PickingState.initial(List<SeparateItemConsultationModel> items) {
    final Map<String, PickingItemState> states = {};

    for (final item in items) {
      states[item.item] = PickingItemState(
        itemId: item.item,
        pickedQuantity: item.exactPhysical,
        isCompleted: item.exactPhysical.compareTo(item.physicalTarget) >= 0,
        totalQuantity: item.physicalTarget,
      );
    }

    return PickingState(states);
  }

  // A leitura em sincronização já integra o físico confirmado. Só as
  // próximas leituras da fila continuam na prévia da grade.
  PickingState reviewedScan(SeparateItemConsultationModel item) {
    final previous = _itemStates[item.item];
    if (previous == null) throw StateError('Linha ausente na grade de separação.');
    var preview = item.exactPhysical;
    for (final op in previous.pendingOperations) {
      if (op.status == PendingOperationStatus.pending) {
        preview = preview + op.quantity;
      }
    }
    return PickingState({
      ..._itemStates,
      item.item: previous.copyWith(totalQuantity: item.physicalTarget).updateQuantity(preview),
    });
  }

  /// Obtém o estado de um item específico
  PickingItemState? getItemState(String itemId) => _itemStates[itemId];

  /// Atualiza a quantidade de um item
  PickingState updateItemQuantity(String itemId, num quantity) =>
      updateExact(itemId, StockShortageQuantity.parse(quantity.toString()));

  PickingState updateExact(String itemId, StockShortageQuantity quantity) {
    final currentState = _itemStates[itemId];
    if (currentState == null) return this;

    final updatedStates = Map<String, PickingItemState>.from(_itemStates);
    updatedStates[itemId] = currentState.updateQuantity(quantity);

    return PickingState(updatedStates);
  }

  /// Adiciona uma operação pendente a um item
  PickingState addPendingOperation(String itemId, StockShortageQuantity quantity, DateTime timestamp) {
    final currentState = _itemStates[itemId];
    if (currentState == null) return this;

    final updatedStates = Map<String, PickingItemState>.from(_itemStates);
    updatedStates[itemId] = currentState.addPendingOperation(quantity, timestamp);

    return PickingState(updatedStates);
  }

  /// Atualiza o status de uma operação pendente
  PickingState updateOperationStatus(
    String itemId,
    DateTime timestamp,
    PendingOperationStatus status, {
    String? errorMessage,
  }) {
    final currentState = _itemStates[itemId];
    if (currentState == null) return this;

    final updatedStates = Map<String, PickingItemState>.from(_itemStates);
    updatedStates[itemId] = currentState.updateOperationStatus(timestamp, status, errorMessage: errorMessage);

    return PickingState(updatedStates);
  }

  /// Remove operações sincronizadas de um item
  PickingState clearSyncedOperations(String itemId) {
    final currentState = _itemStates[itemId];
    if (currentState == null) return this;

    final updatedStates = Map<String, PickingItemState>.from(_itemStates);
    updatedStates[itemId] = currentState.clearSyncedOperations();

    return PickingState(updatedStates);
  }

  /// Marca um item como completo
  PickingState completeItem(String itemId) {
    final currentState = _itemStates[itemId];
    if (currentState == null) return this;

    final updatedStates = Map<String, PickingItemState>.from(_itemStates);
    updatedStates[itemId] = currentState.markAsCompleted();

    return PickingState(updatedStates);
  }

  /// Obtém a quantidade separada de um item
  StockShortageQuantity picked(String itemId) => _itemStates[itemId]?.pickedQuantity ?? StockShortageQuantity.zero;

  num getPickedQuantity(String itemId) {
    return picked(itemId).numeric;
  }

  /// Verifica se um item foi completado
  bool isItemCompleted(String itemId) {
    return _itemStates[itemId]?.isCompleted ?? false;
  }

  /// Conta itens completados
  int get completedItems => _itemStates.values.where((state) => state.isCompleted).length;

  /// Conta total de itens
  int get totalItems => _itemStates.length;

  /// Calcula progresso
  double get progress => totalItems > 0 ? completedItems / totalItems : 0.0;

  /// Verifica se o picking está completo
  bool get isComplete => completedItems == totalItems && totalItems > 0;

  /// Obtém todos os estados dos itens
  Map<String, PickingItemState> get itemStates => Map.unmodifiable(_itemStates);

  /// Retorna o total de operações realmente em andamento (`pending`/`syncing`)
  /// em todos os itens. Alinhado a [PickingItemState.hasPendingSync] para que a
  /// contagem exibida ao usuário não inclua operações já `failed` (revertidas)
  /// ou `synced` (persistidas).
  int getTotalPendingOperations() {
    return _itemStates.values.fold(
      0,
      (sum, state) =>
          sum +
          state.pendingOperations
              .where((op) => op.status == PendingOperationStatus.pending || op.status == PendingOperationStatus.syncing)
              .length,
    );
  }

  /// Retorna as operações pendentes de um item específico
  List<PendingOperation> getPendingOperationsForItem(String itemId) {
    final state = _itemStates[itemId];
    return state?.pendingOperations ?? [];
  }

  /// Verifica se há alguma operação pendente
  bool hasAnyPendingOperations() {
    return _itemStates.values.any((state) => state.hasPendingSync);
  }
}
