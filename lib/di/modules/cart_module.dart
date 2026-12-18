import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_link/check_separation_user_sector_link_usecase.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/data/repositories/cart_opening_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_opening_repository.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/data/repositories/cart_cancellation_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_cancellation_repository.dart';
import 'package:data7_expedicao/domain/services/cart_cancellation_review.dart';
import 'package:get_it/get_it.dart';

import 'package:data7_expedicao/data/repositories/expedition_cancellation_repository_impl.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_usecase.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';

void registerCartModule(GetIt locator) {
  locator.registerLazySingleton<ICartOpeningRepository>(() => CartOpeningRepository());
  locator.registerLazySingleton<AddCartUseCase>(
    () => AddCartUseCase(
      beginEdit: locator<ActiveSeparations>().beginEdit,
      checkLink: locator<CheckSeparationUserSectorLinkUseCase>(),
      opening: locator<ICartOpeningRepository>(),
      progress: locator<BasicConsultationRepository<SeparateProgressConsultationModel>>(),
      cartRepository: locator<BasicRepository<ExpeditionCartModel>>(),
      cartRouteRepository: locator<BasicRepository<ExpeditionCartRouteModel>>(),
      cartRouteInternshipRepository: locator<BasicRepository<ExpeditionCartRouteInternshipModel>>(),
      cartConsultationRepository: locator<BasicConsultationRepository<ExpeditionCartConsultationModel>>(),
      expeditionInternshipRepository: locator<BasicRepository<ExpeditionInternshipModel>>(),
      userSystemRepository: locator<UserSystemRepository>(),
      userSessionService: locator<IUserSessionService>(),
    ),
  );

  // Registrar repositórios para cancelamento de carrinho
  locator.registerLazySingleton<BasicRepository<ExpeditionCancellationModel>>(
    () => ExpeditionCancellationRepositoryImpl(),
  );

  locator.registerLazySingleton<ICartCancellationRepository>(
    () => CartCancellationRepository(
      pending: locator<PendingCartStore>(),
      afterCart: locator<DocumentFinalizationEvents>().afterCart,
    ),
  );
  locator.registerLazySingleton<CancelCartUseCase>(
    () => CancelCartUseCase(
      beginEdit: locator<ActiveSeparations>().beginEdit,
      version: locator<CartEditGuard>().version,
      generation: () => locator<DocumentFinalizationEvents>().generation,
      guardItems: locator<PendingCartStore>().editItems,
      stages: locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>(),
      scans: locator<BasicRepository<SeparationItemModel>>(),
      lines: locator<BasicRepository<SeparateItemModel>>(),
      users: locator<IUserSessionService>(),
      shortages: locator<IStockShortageRepository>(),
      guard: locator<StockShortagePendingGuard>(),
      checkPending: locator<PendingCartStore>().ensureResolved,
      repository: locator<ICartCancellationRepository>(),
      shortageEnabled: StockShortageFeature.isEnabled,
    ),
  );
  locator.registerLazySingleton(
    () => CartCancellationReview(
      locator<CancelCartUseCase>(),
      locator<BasicRepository<ExpeditionCancellationModel>>(),
      locator<BasicRepository<ExpeditionCartModel>>(),
    ),
  );
}
