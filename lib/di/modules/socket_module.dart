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

  locator.registerLazySingleton(
    () => DocumentFinalizationEvents(
      locator<EventService>(),
      locator<ISocketConnectionPort>(),
      locator<BasicConsultationRepository<ExpeditionCheckConsultationModel>>(),
      locator<BasicRepository<ExpeditionCartRouteModel>>(),
      locator<BasicConsultationRepository<SeparateConsultationModel>>(),
      locator<ISeparationFinalizationRepository>(),
    ),
  );
  locator.registerLazySingleton(
    () => CartCancellationEvents(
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
