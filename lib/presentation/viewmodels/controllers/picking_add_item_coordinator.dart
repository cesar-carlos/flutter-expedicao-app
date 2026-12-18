import 'dart:async';

import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/picking_state.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/picking_pending_operations_tracker.dart';

/// Coordena a orquestração assíncrona de adição de itens no picking.
///
/// Extraído de [CardPickingViewModel] (refator F10) para isolar o ciclo de
/// vida de uma operação de sincronização: rastreamento como pendente,
/// chamada do use case, atualização de status no [PickingStateManager],
/// rollback otimista em falha e limpeza tardia das operações sincronizadas.
///
/// O ViewModel mantém os entry points públicos (`addScannedItem` /
/// `updatePickedQuantityWithSync`), faz o update otimista local e a
/// validação, e delega aqui a parte assíncrona. O comportamento observável
/// (ordem das notificações, guards de `disposed`, locks e rollback) é
/// idêntico ao anterior — esta classe apenas recebe os colaboradores via
/// callbacks/dependências injetadas.
class PickingAddItemCoordinator {
  final _tails = <(int, int, String), Future<void>>{};
  final bool Function() _requiresReload;
  final void Function(AddItemSeparationParams) _onConflict;
  final AddItemSeparationUseCase _addItemSeparationUseCase;
  final PickingStateManager _stateManager;
  final PickingPendingOperationsTracker _pendingOperations;
  final bool Function() _isDisposed;
  final void Function() _notifyListeners;
  final void Function() _scheduleQueuedResync;
  final void Function(String itemId, String errorMessage) _notifyOperationError;

  PickingAddItemCoordinator({
    required bool Function() requiresReload,
    required void Function(AddItemSeparationParams) onConflict,
    required AddItemSeparationUseCase addItemSeparationUseCase,
    required PickingStateManager stateManager,
    required PickingPendingOperationsTracker pendingOperations,
    required bool Function() isDisposed,
    required void Function() notifyListeners,
    required void Function() scheduleQueuedResync,
    required void Function(String itemId, String errorMessage) notifyOperationError,
  }) : _requiresReload = requiresReload,
       _onConflict = onConflict,
       _addItemSeparationUseCase = addItemSeparationUseCase,
       _stateManager = stateManager,
       _pendingOperations = pendingOperations,
       _isDisposed = isDisposed,
       _notifyListeners = notifyListeners,
       _scheduleQueuedResync = scheduleQueuedResync,
       _notifyOperationError = notifyOperationError;

  /// Inicia a operação assíncrona, registra-a no tracker de pendências e
  /// aguarda sua conclusão. Os callers continuam fire-and-forget.
  Future<void> executeAsyncAddItem(
    AddItemSeparationParams params,
    UserSystemModel userSystem,
    String itemId,
    num quantity,
    DateTime timestamp, {
    bool Function()? allowed,
  }) async {
    final key = (params.codEmpresa, params.codSepararEstoque, params.itemSepararEstoque);
    final previous = _tails[key];
    Future<void> run() async {
      if (previous != null) await previous;
      if (_isDisposed()) return;
      if (allowed?.call() == false || _requiresReload()) {
        _handleAddItemFailure(
          itemId,
          quantity,
          timestamp,
          BusinessFailure(message: 'Leitura pendente interrompida. Reabra o carrinho.'),
        );
        return;
      }
      await _performAddItemOperation(params, userSystem, itemId, quantity, timestamp);
    }

    final operation = run();
    _tails[key] = operation;
    _pendingOperations.track(itemId, operation);
    try {
      await operation;
    } finally {
      if (identical(_tails[key], operation)) _tails.remove(key);
      if (!_isDisposed()) _scheduleQueuedResync();
    }
  }

  Future<void> _performAddItemOperation(
    AddItemSeparationParams params,
    UserSystemModel userSystem,
    String itemId,
    num quantity,
    DateTime timestamp,
  ) async {
    try {
      _updateOperationStatus(itemId, timestamp, PendingOperationStatus.syncing);

      final result = await _addItemSeparationUseCase.call(params, userSystem: userSystem);

      await result.fold(
        (success) async {
          if (!_isDisposed()) {
            final state = _stateManager.pickingState.getItemState(itemId);
            if (state != null && state.pendingOperations.any((op) => op.timestamp == timestamp)) {
              // Só a prévia inclui as leituras ainda na fila. O total persistido vem do servidor.
              final queued = state.pendingOperations
                  .where((op) => op.status == PendingOperationStatus.pending)
                  .fold<StockShortageQuantity>(
                    StockShortageQuantity.zero,
                    (sum, op) => sum + StockShortageQuantity.parse(op.quantity.toString()),
                  );
              _stateManager.updateExact(itemId, success.updatedSeparateItem.exactPhysical + queued);
            }
          }
          _updateOperationStatus(itemId, timestamp, PendingOperationStatus.synced);

          unawaited(
            Future<void>.delayed(const Duration(seconds: 2), () {
              if (!_isDisposed()) {
                _stateManager.clearSyncedOperations(itemId);
                _notifyListeners();
                _scheduleQueuedResync();
              }
            }).catchError((Object e, StackTrace s) {
              AppLogger.warning(
                'Falha no delayed de limpeza de operação sincronizada',
                tag: 'CardPickingViewModel',
                error: e,
                stackTrace: s,
              );
            }),
          );
        },
        (failure) async {
          if (!_isDisposed() && failure is AppFailure && const {'50092', 'SCAN_UNCONFIRMED'}.contains(failure.code)) {
            _onConflict(params);
          }
          _handleAddItemFailure(itemId, quantity, timestamp, failure);
        },
      );
    } catch (e) {
      _handleAddItemFailure(itemId, quantity, timestamp, e);
    }
  }

  void _handleAddItemFailure(String itemId, num quantity, DateTime timestamp, dynamic error) {
    if (_isDisposed()) return;
    final errorMessage = AppFailure.forUser(error, fallback: 'Não foi possível adicionar o item. Tente novamente.');
    _stateManager.revertQuantityAndMarkOperationFailed(itemId, quantity, timestamp, errorMessage);
    _notifyListeners();
    _notifyOperationError(itemId, errorMessage);
  }

  void _updateOperationStatus(
    String itemId,
    DateTime timestamp,
    PendingOperationStatus status, {
    String? errorMessage,
  }) {
    if (_isDisposed()) return;
    _stateManager.updateOperationStatus(itemId, timestamp, status, errorMessage: errorMessage);
    _notifyListeners();
  }
}
