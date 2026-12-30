import 'package:data7_expedicao/data/datasources/erp_item_archive.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/shortage_deletion.dart';
import 'package:data7_expedicao/domain/services/separation_line_edits.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/data/repositories/scan_review.dart';
import 'package:data7_expedicao/data/services/cart_cancellation_events.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:uuid/uuid.dart';
import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/data/datasources/stock_shortage_pending_store.dart';
import 'package:data7_expedicao/data/repositories/stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';
import 'package:data7_expedicao/presentation/viewmodels/stock_shortage_viewmodel.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:get_it/get_it.dart';

import 'package:data7_expedicao/core/metrics/metrics_collector.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_unidade_medida_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/domain/services/separate_item_unit_conversions_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';

import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/separated_products_viewmodel.dart';

void registerPickingModule(GetIt locator) {
  locator.registerFactory(
    () => SeparatedProductsViewModel.withDependencies(
      locator<BasicConsultationRepository<SeparationItemConsultationModel>>(),
      locator<DeleteItemSeparationUseCase>(),
      locator<SeparateCartInternshipEventRepository>(),
      locator<CancelCartUseCase>(),
      locator<CartEditGuard>(),
      locator<ISocketConnectionPort>(),
      locator<ActiveSeparations>(),
    ),
  );
  locator.registerLazySingleton<StockShortagePendingGuard>(
    () => StockShortagePendingGuard(
      store: locator<IStockShortagePendingStore>(),
      config: locator<IAppConfigService>(),
      users: locator<IUserSessionService>(),
    ),
  );
  locator.registerLazySingleton<IStockShortageRepository>(() => StockShortageRepository());
  locator.registerLazySingleton<IStockShortagePendingStore>(() => StockShortagePendingStore());
  final lineEdits = SeparationLineEdits();
  Future<void> review(StockShortageCommand command, bool background, bool Function() current) async {
    final row = command.payload;
    await locator<ScanReview>().reviewShortage(
      row,
      current: current,
      deletion: command.event == ShortageDeletion.event,
    );
    if (!current()) throw StateError('Sessão alterada');
    await locator<CartCancellationEvents>().refreshBalance(
      row['CodEmpresa'],
      row['CodSepararEstoque'],
      source: background ? null : SocketConfig.sessionId,
      requireConfirmation: true,
      requireActiveBalance: command.event != ShortageDeletion.event,
    );
  }

  locator.registerLazySingleton(
    () => ShortageDeletion(
      locator<IStockShortagePendingStore>(),
      locator<IRecoveryInbox>(),
      lineEdits,
      locator<ScanReview>().proveDeletion,
      review,
    ),
  );
  locator.registerLazySingleton<StockShortageUseCase>(
    () => StockShortageUseCase(
      lineEdits: lineEdits,
      archiveCancelled: locator<ErpItemArchive>().shortage,
      inbox: locator<IRecoveryInbox>(),
      review: review,
      deletion: locator<ShortageDeletion>(),
      beginEdit: locator<ActiveSeparations>().beginEdit,
      guardItems: locator<PendingCartStore>().editItems,
      repository: locator<IStockShortageRepository>(),
      store: locator<IStockShortagePendingStore>(),
      newOperation: const Uuid().v4,
    ),
  );
  locator.registerFactory<StockShortageViewModel>(
    () => StockShortageViewModel(
      active: locator<ActiveSeparations>(),
      useCase: locator<StockShortageUseCase>(),
      users: locator<IUserSessionService>(),
      config: locator<IAppConfigService>(),
      session: () => SocketConfig.sessionId,
    ),
  );

  locator.registerLazySingleton<PickingStateManager>(() => PickingStateManager());

  locator.registerLazySingleton<CartValidationService>(
    () => CartValidationService(
      scans: locator<BasicConsultationRepository<SeparationItemConsultationModel>>(),
      repository: locator<BasicConsultationRepository<SeparateItemConsultationModel>>(),
    ),
  );

  locator.registerLazySingleton<SeparateItemUnitConversionsService>(
    () => SeparateItemUnitConversionsService(
      repository: locator<BasicConsultationRepository<SeparateItemUnidadeMedidaConsultationModel>>(),
    ),
  );

  locator.registerLazySingleton<AddItemSeparationUseCase>(
    () => AddItemSeparationUseCase(
      lineEdits: lineEdits,
      beginEdit: locator<ActiveSeparations>().beginEdit,
      generation: () => locator<DocumentFinalizationEvents>().generation,
      guardItems: locator<PendingCartStore>().editItems,
      shortageGuard: locator<StockShortagePendingGuard>(),
      separateItemRepository: locator<BasicRepository<SeparateItemModel>>(),
      separationItemRepository: locator<BasicRepository<SeparationItemModel>>(),
      userSessionService: locator<IUserSessionService>(),
      metricsCollector: locator<MetricsCollector>(),
    ),
  );

  locator.registerLazySingleton<DeleteItemSeparationUseCase>(
    () => DeleteItemSeparationUseCase(
      beginEdit: locator<ActiveSeparations>().beginEdit,
      generation: () => locator<DocumentFinalizationEvents>().generation,
      guardItems: locator<PendingCartStore>().editItems,
      shortageGuard: locator<StockShortagePendingGuard>(),
      separateItemRepository: locator<BasicRepository<SeparateItemModel>>(),
      separationItemRepository: locator<BasicRepository<SeparationItemModel>>(),
      separateRepository: locator<BasicRepository<SeparateModel>>(),
      userSessionService: locator<IUserSessionService>(),
    ),
  );

  locator.registerFactory<CardPickingViewModel>(
    () => CardPickingViewModel.withDependencies(
      active: locator<ActiveSeparations>(),
      editGuard: locator<CartEditGuard>(),
      shortageStore: locator<IStockShortagePendingStore>(),
      shortageConfig: locator<IAppConfigService>(),
      socket: locator<ISocketConnectionPort>(),
      repository: locator<BasicConsultationRepository<SeparateItemConsultationModel>>(),
      sectorStockRepository: locator<BasicRepository<ExpeditionSectorStockModel>>(),
      filtersStorage: locator<IFiltersStorageService>(),
      addItemSeparationUseCase: locator<AddItemSeparationUseCase>(),
      saveSeparationCartUseCase: locator<SaveSeparationCartUseCase>(),
      userSessionService: locator<IUserSessionService>(),
      cartEventRepository: locator<SeparateCartInternshipEventRepository>(),
      shelfScanningService: locator<ShelfScanningService>(),
      stateManager: locator<PickingStateManager>(),
      cartValidationService: locator<CartValidationService>(),
      unitConversions: locator<SeparateItemUnitConversionsService>(),
      metricsCollector: _resolveMetricsCollector(locator),
    ),
  );
}

MetricsCollector? _resolveMetricsCollector(GetIt locator) {
  try {
    return locator<MetricsCollector>();
  } catch (_) {
    return null;
  }
}
