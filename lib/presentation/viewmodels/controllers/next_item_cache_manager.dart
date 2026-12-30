import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';

/// Gerencia o cache do "próximo item" a separar no fluxo de picking.
///
/// Extraído de [CardPickingViewModel] (refator F8) para isolar o estado do
/// cache e a regra de "qual é o próximo item pendente na ordem atual".
///
/// Classe pura/testável: não depende de `ChangeNotifier`, locator nem
/// `BuildContext`. Recebe a lista de itens e os predicados de estado via
/// parâmetros, preservando exatamente o comportamento anterior do
/// ViewModel.
class NextItemCacheManager {
  SeparateItemConsultationModel? _cache;

  /// Item atualmente em cache. Pode estar desatualizado se a lista mudou
  /// sem uma chamada a [update].
  SeparateItemConsultationModel? get current => _cache;

  /// Limpa o cache (espelha o antigo `_clearNextItemCache`).
  void clear() {
    _cache = null;
  }

  /// Recalcula o cache a partir da lista atual de itens
  /// (espelha o antigo `_updateNextItemCache`).
  void update(List<SeparateItemConsultationModel> items, bool Function(String itemId) isItemCompleted) {
    _cache = _findNext(items, isItemCompleted);
  }

  /// Retorna o item em cache ou, se nulo, calcula sob demanda sem
  /// persistir no cache. Espelha o padrão antigo
  /// `_nextItemCache ?? _findNextItemFromCurrentOrder()`.
  SeparateItemConsultationModel? currentOrCompute(
    List<SeparateItemConsultationModel> items,
    bool Function(String itemId) isItemCompleted,
  ) {
    return _cache ?? _findNext(items, isItemCompleted);
  }

  /// Quantidade máxima que ainda pode ser separada para o próximo item em
  /// cache, descontando as leituras atuais e a falta registrada na linha.
  /// Mantém o mínimo 1 exigido pelo seletor; a leitura valida o saldo real.
  StockShortageQuantity maxQuantity(StockShortageQuantity Function(String itemId) getPickedQuantity) {
    final nextItem = _cache;
    if (nextItem == null) return StockShortageQuantity.parse('999');
    final pickedQuantity = getPickedQuantity(nextItem.item);
    final remaining = nextItem.physicalTarget.remainingAfter(pickedQuantity);
    // Uma caixa pode representar menos de uma unidade do pedido.
    if (nextItem.unidadeMedidas.length > 1) return StockShortageQuantity.maximum;
    return remaining.compareTo(StockShortageQuantity.one) < 0 ? StockShortageQuantity.one : remaining;
  }

  SeparateItemConsultationModel? _findNext(
    List<SeparateItemConsultationModel> items,
    bool Function(String itemId) isItemCompleted,
  ) {
    for (final item in items) {
      if (!isItemCompleted(item.item)) {
        return item;
      }
    }

    return null;
  }
}
