import 'package:data7_expedicao/data/datasources/erp_item_archive.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'package:data7_expedicao/data/datasources/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/data/repositories/separation_cancellation_query.dart';
import 'package:data7_expedicao/data/repositories/recovery_blocks_query.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/data/repositories/cart_edition_repository.dart';
import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/data/repositories/cart_operation.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/data/datasources/pending_scans.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/data/repositories/scan_review.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/data/services/pending_cart_review.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';
import 'package:data7_expedicao/data/services/cart_cancellation_events.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_check_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:get_it/get_it.dart';

import 'package:data7_expedicao/data/repositories/event_repository/event_generic_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/event_repository/separate_cart_internship_event_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/event_repository/separate_event_repository_impl.dart';
import 'package:data7_expedicao/data/services/event_service_impl.dart';
import 'package:data7_expedicao/data/services/servidor_emergencia_service.dart';
import 'package:data7_expedicao/data/services/socket_service.dart';
import 'package:data7_expedicao/domain/services/i_servidor_emergencia_service.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/repositories/separate_event_repository.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/servidor_emergencia_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';

void registerSocketModule(GetIt locator) {
  locator.registerLazySingleton<IRecoveryInbox>(RecoveryInbox.new);
  locator.registerLazySingleton(() => SocketService());
  locator.registerLazySingleton<ISocketConnectionPort>(() => locator<SocketService>());

  locator.registerLazySingleton(SocketViewModel.new);

  locator.registerLazySingleton<EventService>(() => EventServiceImpl());

  locator.registerLazySingleton<IServidorEmergenciaService>(
    () => ServidorEmergenciaService(eventService: locator<EventService>(), socket: locator<ISocketConnectionPort>()),
  );

  locator.registerLazySingleton(
    () => ServidorEmergenciaViewModel(
      service: locator<IServidorEmergenciaService>(),
      socket: locator<ISocketConnectionPort>(),
    ),
  );

  final active = ActiveSeparations();
  active.enableRecovery(queryRecoveryBlocks, (company, document, route, item) async {
    final rows = await locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>()
        .selectConsultation(
          QueryBuilder()
            ..equals('CodEmpresa', company)
            ..equals('CodCarrinhoPercurso', route)
            ..equals('Item', item),
        );
    if (rows.length != 1) return 0;
    final stage = rows.single;
    if (stage.codEmpresa != company ||
        stage.codOrigem != document ||
        stage.origem.code != 'SE' ||
        stage.codCarrinhoPercurso != route ||
        stage.item != item ||
        stage.situacao.code != 'SEPARANDO') {
      return 0;
    }
    return stage.codCarrinho;
  });
  locator.registerSingleton(active);
  locator.registerLazySingleton(
    () =>
        ErpItemArchive(locator<PendingCartReview>().cancelledItemStage, locator<BasicRepository<SeparateItemModel>>()),
  );
  locator.registerLazySingleton(
    () => ScanReview(
      locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>(),
      locator<BasicRepository<SeparateItemModel>>(),
      locator<BasicRepository<SeparationItemModel>>(),
    ),
  );
  locator.registerLazySingleton(
    () => PendingScans(
      () async {
        final generation = locator<DocumentFinalizationEvents>().generation;
        final login = await locator<IUserSessionService>().loadUserSession();
        final user = login?.userSystemModel;
        final company = user?.codEmpresa;
        final session = SocketConfig.sessionId;
        if (login == null ||
            login.ativo != Situation.ativo ||
            login.codLoginApp <= 0 ||
            user == null ||
            user.ativo != Situation.ativo ||
            user.codUsuario <= 0 ||
            company == null ||
            company <= 0 ||
            session == null ||
            !SocketConfig.isConnected ||
            generation != locator<DocumentFinalizationEvents>().generation) {
          throw StateError('Confira a sessão da bipagem.');
        }
        return (
          server: SocketConfig.socketUrl,
          company: company,
          user: user.codUsuario,
          login: login.codLoginApp,
          session: session,
          generation: generation,
        );
      },
      (row) => locator<ScanReview>().stage(row),
      (row, item) async {
        final user = (await locator<IUserSessionService>().loadUserSession())?.userSystemModel;
        if (user == null || user.codEmpresa != row['CodEmpresa'] || user.codUsuario != row['CodUsuario']) {
          throw StateError('Operador alterado durante a revisão da bipagem.');
        }
        return locator<ScanReview>().review({...row, 'CodSetorEstoqueUsuario': user.codSetorEstoque ?? 0}, item);
      },
      archiveCancelled: (scope, login, row, item, demand, current) =>
          locator<ErpItemArchive>().scan(scope, login, row, item, demand, current),
      confirmRecovery: (company, document, localScan) => locator<CartCancellationEvents>().refreshBalance(
        company,
        document,
        requireConfirmation: true,
        localScan: localScan,
        source: localScan == null ? null : SocketConfig.sessionId,
      ),
      inbox: locator<IRecoveryInbox>(),
      isCurrent: (s) {
        final monitor = locator<DocumentFinalizationEvents>();
        return monitor.acceptsEvents &&
            monitor.generation == s.generation &&
            monitor.acceptsCompany(s.company) &&
            !SessionGeneration.changingServer &&
            SocketConfig.isConnected &&
            SocketConfig.socketUrl == s.server &&
            SocketConfig.sessionId == s.session;
      },
      beginEdit: active.beginEdit,
    ),
  );
  active.checkScans = (company, id) => locator<PendingScans>().ensureResolved(company, id);
  final access = OperatorAccess();
  locator.registerSingleton<OperatorAccess>(access);
  active.access = access;
  SocketRequestHelper.prepareMutation = active.prepareMutation;
  SocketRequestHelper.verifyMutation = active.verifyMutation;
  locator.registerLazySingleton(() => const CartEditionRepository());
  locator.registerLazySingleton(
    () => CartEditGuard(
      locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>(),
      locator<CartEditionRepository>().version,
    ),
  );
  locator.registerLazySingleton(
    () => PendingCartReview(
      locator<DocumentFinalizationEvents>(),
      locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>(),
      locator<BasicRepository<ExpeditionCartModel>>(),
      locator<BasicRepository<SeparationItemModel>>(),
      locator<BasicConsultationRepository<SeparateProgressConsultationModel>>(),
      locator<BasicRepository<ExpeditionCancellationModel>>(),
      recoveryVersion: locator<CartEditionRepository>().recoveryVersion,
      reopened: locator<CartEditionRepository>().reopened,
      version: locator<CartEditionRepository>().version,
      originalStages: locator<BasicRepository<ExpeditionCartRouteInternshipModel>>(),
    ),
  );
  locator.registerLazySingleton(
    () => PendingCartStore(
      () async {
        final user = (await locator<IUserSessionService>().loadUserSession())?.userSystemModel?.codUsuario;
        final session = SocketConfig.sessionId;
        if (user == null || user <= 0 || session == null || session.isEmpty || !SocketConfig.isConnected) {
          throw StateError('Sessão indisponível para validar o carrinho.');
        }
        final generation = locator<DocumentFinalizationEvents>().generation;
        return (server: SocketConfig.socketUrl, user: user, session: session, generation: generation);
      },
      locator<PendingCartReview>().check,
      beginEdit: active.beginEdit,
      resolve: resolveCartOperation,
      acceptsCompany: (company) {
        final monitor = locator<DocumentFinalizationEvents>();
        return monitor.acceptsEvents && monitor.acceptsCompany(company) && access.permits(company);
      },
      cancelledByErp: locator<PendingCartReview>().cancelledByErp,
      generation: () => locator<DocumentFinalizationEvents>().generation,
    ),
  );
  Future<bool> recoverShortages({int? expectedCompany, int? document}) async {
    final monitor = locator<DocumentFinalizationEvents>();
    final generation = monitor.generation;
    final epoch = SessionGeneration.current;
    final session = SocketConfig.sessionId;
    if (session == null || !SocketConfig.isConnected) return false;
    final server = SocketConfig.socketUrl;
    bool current() =>
        monitor.acceptsEvents &&
        monitor.generation == generation &&
        epoch == SessionGeneration.current &&
        !SessionGeneration.changingServer &&
        SocketConfig.isConnected &&
        SocketConfig.sessionId == session &&
        SocketConfig.socketUrl == server;
    final login = await locator<IUserSessionService>().loadUserSession();
    final user = login?.userSystemModel;
    final company = user?.codEmpresa;
    if (!current() ||
        login == null ||
        user == null ||
        company == null ||
        (expectedCompany != null && expectedCompany != company) ||
        !monitor.acceptsCompany(company) ||
        login.ativo != Situation.ativo ||
        user.ativo != Situation.ativo) {
      return false;
    }
    final useCase = locator<StockShortageUseCase>();
    final scope = '$server|${user.codUsuario}';
    await useCase.recover(
      document: document,
      scope: scope,
      company: company,
      login: login.codLoginApp,
      user: user.codUsuario,
      sector: user.codSetorEstoque ?? 0,
      current: current,
    );
    return (document == null || !await useCase.store.hasPending(scope, company, document)) && current();
  }

  locator.registerLazySingleton(
    () => DocumentFinalizationEvents(
      locator<EventService>(),
      locator<ISocketConnectionPort>(),
      locator<BasicConsultationRepository<ExpeditionCheckConsultationModel>>(),
      locator<BasicRepository<ExpeditionCartRouteModel>>(),
      locator<BasicConsultationRepository<SeparateConsultationModel>>(),
      locator<ISeparationFinalizationRepository>(),
      active: locator<ActiveSeparations>(),
      cancellationAudit: locator<BasicRepository<ExpeditionCancellationModel>>(),
      cancellationHeaders: locator<BasicRepository<SeparateModel>>(),
      readCancellation: queryCancellation,
      server: () => SocketConfig.isInitialized ? SocketConfig.socketUrl : null,
      recoverCancelled: (company, id) async {
        final results = await Future.wait([
          locator<PendingCartStore>().recoverDocument(company, id),
          locator<PendingScans>().recover(company: company, document: id),
          recoverShortages(expectedCompany: company, document: id),
        ]);
        return results.every((resolved) => resolved);
      },
      recoverPending: () async {
        try {
          locator<CartCancellationEvents>().monitorGrouping();
        } finally {
          await Future.wait([
            locator<PendingCartStore>().recover(),
            locator<PendingScans>().recover(),
            recoverShortages(),
            locator<CartCancellationEvents>().retryPendingBalances(),
          ]);
        }
      },
    ),
  );
  locator.registerLazySingleton(
    () => CartCancellationEvents(
      session: () => SocketConfig.sessionId,
      recoverCarts: (company, carts) => locator<PendingCartStore>().recoverCarts(company, carts),
      recoverDocument: (company, document) => locator<PendingCartStore>().recoverDocument(company, document),
      version: locator<CartEditGuard>().version,
      locator<EventService>(),
      locator<BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel>>(),
      locator<BasicConsultationRepository<SeparateConsultationModel>>(),
      finalizations: locator<DocumentFinalizationEvents>(),
    ),
  );
  locator.registerLazySingleton<EventGenericRepositoryImpl<SeparateConsultationModel>>(
    () => EventGenericRepositoryImpl(
      locator<EventService>(),
      'separar',
      cancellations: locator<CartCancellationEvents>(),
    ),
  );

  locator.registerLazySingleton<SeparateEventRepository>(
    () => SeparateEventRepositoryImpl(
      locator<EventGenericRepositoryImpl<SeparateConsultationModel>>(),
      locator<EventService>(), // Adicionar esta dependência
    ),
  );

  locator.registerLazySingleton<EventGenericRepositoryImpl<ExpeditionCartRouteInternshipConsultationModel>>(
    () => EventGenericRepositoryImpl(
      locator<EventService>(),
      'carrinho.percurso.estagio',
      cancellations: locator<CartCancellationEvents>(),
    ),
  );

  locator.registerLazySingleton<SeparateCartInternshipEventRepository>(
    () => SeparateCartInternshipEventRepositoryImpl(
      locator<EventGenericRepositoryImpl<ExpeditionCartRouteInternshipConsultationModel>>(),
    ),
  );
}
