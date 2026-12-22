import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:result_dart/result_dart.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/services/notification_service.dart';
import 'package:data7_expedicao/data/services/filters_storage_service.dart';
import 'package:data7_expedicao/data/services/user_session_service.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/filter/separation_filters_model.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/separate_event_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'package:data7_expedicao/domain/usecases/resolve_separation_user_link/resolve_separation_user_link_usecase.dart';
import 'package:data7_expedicao/presentation/coordinators/separation_print_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/auth_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/screens/separation_screen.dart';

import 'separation_screen_not_linked_test.mocks.dart';

@GenerateMocks([
  BasicConsultationRepository,
  BasicRepository,
  FiltersStorageService,
  SeparateEventRepository,
  AudioService,
  NotificationService,
  UserSessionService,
  ResolveSeparationUserLinkUseCase,
])
void main() {
  late MockBasicConsultationRepository<SeparateConsultationModel> mockRepository;
  late MockBasicRepository<ExpeditionSectorStockModel> mockSectorRepository;
  late MockFiltersStorageService mockFiltersStorage;
  late MockSeparateEventRepository mockEventRepository;
  late MockAudioService mockAudioService;
  late MockNotificationService mockNotificationService;
  late MockUserSessionService mockUserSessionService;
  late MockResolveSeparationUserLinkUseCase mockResolveUseCase;

  late SeparationViewModel viewModel;
  late _Auth auth;

  AppUser createAppUserWithSector({int codUsuario = 1, int? codSetorEstoque = 10, int company = 1}) {
    final userSystemMap = <String, dynamic>{
      'CodUsuario': codUsuario,
      'CodEmpresa': company,
      'CodLoginApp': 1,
      'Ativo': 'S',
      'CodSetorEstoque': codSetorEstoque,
      'NomeUsuario': 'Test User',
    };
    final userSystem = UserSystemModel.fromJson(userSystemMap);
    return AppUser(
      codLoginApp: 1,
      ativo: Situation.ativo,
      nome: 'Test',
      codUsuario: codUsuario,
      userSystemModel: userSystem,
    );
  }

  SeparateConsultationModel createSeparation({String codUsuariosSeparacao = '2'}) {
    return SeparateConsultationModel.fromJson({
      'CodEmpresa': 1,
      'CodSepararEstoque': 100,
      'Origem': 'SE',
      'CodOrigem': 1,
      'CodTipoOperacaoExpedicao': 1,
      'NomeTipoOperacaoExpedicao': 'Op Test',
      'Situacao': 'AGUARDANDO',
      'TipoEntidade': 'C',
      'DataEmissao': '2024-01-15',
      'HoraEmissao': '10:00',
      'CodEntidade': 1,
      'NomeEntidade': 'Ent Test',
      'CodPrioridade': 1,
      'NomePrioridade': 'Normal',
      'CodSetoresEstoque': '1',
      'CodUsuariosSeparacao': codUsuariosSeparacao,
    });
  }

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    provideDummy<Result<bool>>(Success(false));
    if (!GetIt.I.isRegistered<BasicConsultationRepository<SeparateConsultationModel>>()) {
      setupLocator();
    }
  });

  setUp(() {
    locator<OperatorAccess>().confirm(1);
    auth = _Auth()..change(createAppUserWithSector());
    mockRepository = MockBasicConsultationRepository<SeparateConsultationModel>();
    mockSectorRepository = MockBasicRepository<ExpeditionSectorStockModel>();
    mockFiltersStorage = MockFiltersStorageService();
    mockEventRepository = MockSeparateEventRepository();
    mockAudioService = MockAudioService();
    mockNotificationService = MockNotificationService();
    mockUserSessionService = MockUserSessionService();
    mockResolveUseCase = MockResolveSeparationUserLinkUseCase();

    when(mockFiltersStorage.loadSeparationFilters()).thenAnswer((_) async => const SeparationFiltersModel());
    when(mockFiltersStorage.saveSeparationFilters(any)).thenAnswer((_) async {});
    when(mockEventRepository.listeners).thenReturn([]);
    when(mockEventRepository.hasListener(any)).thenReturn(false);

    when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [createSeparation()]);

    viewModel = SeparationViewModel.withDependencies(
      mockRepository,
      mockFiltersStorage,
      mockSectorRepository,
      mockEventRepository,
      mockAudioService,
      mockNotificationService,
    );

    GetIt.I.pushNewScope(
      init: (GetIt scope) {
        scope.registerSingleton<IUserSessionService>(mockUserSessionService);
        scope.registerSingleton<UserSessionService>(mockUserSessionService);
        scope.registerSingleton<ResolveSeparationUserLinkUseCase>(mockResolveUseCase);
      },
    );

    when(mockUserSessionService.loadUserSession()).thenAnswer((_) async => createAppUserWithSector());
    when(mockResolveUseCase.call(any)).thenAnswer((_) async => Success(false));
  });

  tearDown(() {
    auth.dispose();
    viewModel.dispose();
    GetIt.I.popScope();
  });

  Future<void> pumpScreen(WidgetTester tester) {
    return tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthViewModel>.value(value: auth),
            ChangeNotifierProvider<SeparationViewModel>.value(value: viewModel),
            ChangeNotifierProvider<SocketViewModel>.value(value: locator<SocketViewModel>()),
          ],
          child: SeparationScreen(printCoordinator: _PrintCoordinator()),
        ),
      ),
    );
  }

  FloatingActionButton nextButton(WidgetTester tester) =>
      tester.widget<FloatingActionButton>(find.widgetWithText(FloatingActionButton, 'Próxima Separação'));

  for (final sector in <int?>[null, 0, -1, 10]) {
    testWidgets('next separation reflects sector $sector', (tester) async {
      auth.change(createAppUserWithSector(codSetorEstoque: sector));
      await pumpScreen(tester);
      await tester.pumpAndSettle();
      final button = nextButton(tester);
      expect(button.onPressed != null, sector == 10);
      if (sector != 10) {
        expect(find.byIcon(Icons.lock_outline), findsOneWidget);
        await tester.tap(find.text('Próxima Separação'));
        await tester.pumpAndSettle();
        verifyNever(mockUserSessionService.hasActiveSession());
        expect(find.text('Buscando...'), findsNothing);
        expect(find.text('Configuração Inválida'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('a missing credential blocks a positive sector without contacting the queue', (tester) async {
    auth.credential = false;
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    expect(nextButton(tester).onPressed, isNull);
    await tester.tap(find.text('Próxima Separação'));
    await tester.pump();
    verifyNever(mockUserSessionService.hasActiveSession());
  });

  testWidgets('a positive sector allows only one request while loading', (tester) async {
    final pending = Completer<bool>();
    when(mockUserSessionService.hasActiveSession()).thenAnswer((_) => pending.future);
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Próxima Separação'));
    await tester.tap(find.text('Próxima Separação'));
    await tester.pump();
    final loading = tester.widget<FloatingActionButton>(find.widgetWithText(FloatingActionButton, 'Buscando...'));
    expect(loading.onPressed, isNull);
    verify(mockUserSessionService.hasActiveSession()).called(1);
    auth.change(createAppUserWithSector(codUsuario: 2));
    await tester.pump();
    expect(nextButton(tester).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(false);
    await tester.pump();
  });

  testWidgets('next separation follows logout and operator changes without reopening the screen', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    final oldPress = nextButton(tester).onPressed!;
    auth.change(null);
    oldPress();
    await tester.pump();
    expect(nextButton(tester).onPressed, isNull);
    auth.change(createAppUserWithSector(codUsuario: 2, codSetorEstoque: 0));
    await tester.pump();
    expect(nextButton(tester).onPressed, isNull);
    auth.change(createAppUserWithSector(codUsuario: 3, codSetorEstoque: 7));
    await tester.pump();
    expect(nextButton(tester).onPressed, isNotNull);
  });

  testWidgets('should block an old row after switching company with the same operator', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    expect(find.text('Abrir Separação'), findsOneWidget);
    final other = createAppUserWithSector(company: 2);
    auth.change(other);
    when(mockUserSessionService.loadUserSession()).thenAnswer((_) async => other);
    await tester.tap(find.text('Abrir Separação'));
    await tester.pumpAndSettle();
    verifyNever(mockResolveUseCase.call(any));
    expect(find.textContaining('Confirme o operador e a empresa'), findsOneWidget);
  });

  testWidgets(
    'when user has sector and separation is not linked tapping Abrir Separação shows SnackBar and does not navigate',
    (WidgetTester tester) async {
      await pumpScreen(tester);

      viewModel.loadSeparations();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Abrir Separação'), findsOneWidget);
      await tester.tap(find.text('Abrir Separação'));
      await tester.pumpAndSettle();

      expect(find.text(UIConstants.separationNotAssignedToUserMessage), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets('should stop event monitoring when the screen is disposed', (WidgetTester tester) async {
    await pumpScreen(tester);
    await tester.pump();

    verify(mockEventRepository.addConsultationListener(any)).called(1);

    await tester.pumpWidget(const SizedBox.shrink());

    verify(mockEventRepository.removeConsultationListener(any)).called(1);
    expect(viewModel.isScreenVisible, isFalse);
  });
}

class _Auth extends Fake with ChangeNotifier implements AuthViewModel {
  @override
  AppUser? currentUser;
  @override
  bool get isAuthenticated => currentUser != null;
  bool credential = true;
  @override
  bool get queueReady => credential && isAuthenticated;
  @override
  int queueGeneration = 0;

  void change(AppUser? user) {
    queueGeneration++;
    currentUser = user;
    notifyListeners();
  }
}

class _PrintCoordinator extends Fake implements SeparationPrintCoordinator {}
