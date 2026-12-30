import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_save_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/core/validation/common/socket_validation_helper.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/filter/carts_filters_model.dart';
import 'package:data7_expedicao/domain/models/filter/pending_products_filters_model.dart';
import 'package:data7_expedicao/domain/models/filter/separate_items_filters_model.dart';
import 'package:data7_expedicao/domain/models/filter/separation_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_unidade_medida_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';
import 'package:data7_expedicao/domain/services/separate_item_unit_conversions_service.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';

class FakeConsultationRepository<T> implements BasicConsultationRepository<T> {
  FakeConsultationRepository({required this.onSelect});

  Future<List<T>> Function(QueryBuilder queryBuilder) onSelect;
  int selectCallCount = 0;

  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) {
    selectCallCount += 1;
    return onSelect(queryBuilder);
  }
}

class FakeBasicRepository<T> implements BasicRepository<T> {
  FakeBasicRepository({Future<List<T>> Function(QueryBuilder queryBuilder)? onSelect})
    : onSelect = onSelect ?? ((_) async => <T>[]);

  Future<List<T>> Function(QueryBuilder queryBuilder) onSelect;

  @override
  Future<List<T>> delete(T entity) async => <T>[];

  @override
  Future<List<T>> insert(T entity) async => <T>[];

  @override
  Future<List<T>> select(QueryBuilder queryBuilder) => onSelect(queryBuilder);

  @override
  Future<List<T>> update(T entity) async => <T>[];
}

class FakeFiltersStorageService implements IFiltersStorageService {
  PendingProductsFiltersModel pendingProductsFilters = const PendingProductsFiltersModel();

  @override
  Future<void> clearCartsFilters() async {}

  @override
  Future<void> clearPendingProductsFilters() async {
    pendingProductsFilters = const PendingProductsFiltersModel();
  }

  @override
  Future<void> clearSeparateItemsFilters() async {}

  @override
  Future<void> clearSeparationFilters() async {}

  @override
  Future<bool> hasSavedCartsFilters() async => false;

  @override
  Future<bool> hasSavedPendingProductsFilters() async => pendingProductsFilters.isNotEmpty;

  @override
  Future<bool> hasSavedSeparateItemsFilters() async => false;

  @override
  Future<bool> hasSavedSeparationFilters() async => false;

  @override
  Future<CartsFiltersModel> loadCartsFilters() async => const CartsFiltersModel();

  @override
  Future<PendingProductsFiltersModel?> loadPendingProductsFilters() async => pendingProductsFilters;

  @override
  Future<SeparateItemsFiltersModel> loadSeparateItemsFilters() async => const SeparateItemsFiltersModel();

  @override
  Future<SeparationFiltersModel> loadSeparationFilters() async => const SeparationFiltersModel();

  @override
  Future<void> saveCartsFilters(CartsFiltersModel filters) async {}

  @override
  Future<void> savePendingProductsFilters(PendingProductsFiltersModel filters) async {
    pendingProductsFilters = filters;
  }

  @override
  Future<void> saveSeparateItemsFilters(SeparateItemsFiltersModel filters) async {}

  @override
  Future<void> saveSeparationFilters(SeparationFiltersModel filters) async {}
}

class FakeUserSessionService implements IUserSessionService {
  AppUser? session;

  @override
  Future<void> clearUserSession() async {
    session = null;
  }

  @override
  Future<bool> hasActiveSession() async => session != null;

  @override
  Future<bool> isUserLoggedIn() async => session != null;

  @override
  Future<AppUser?> loadUserSession() async => session;

  @override
  Future<void> saveUserSession(AppUser appUser) async {
    session = appUser;
  }

  @override
  Future<void> updateUserSession(AppUser appUser) async {
    session = appUser;
  }
}

class FakeSeparateCartInternshipEventRepository implements SeparateCartInternshipEventRepository {
  final List<EventListenerModel> _listeners = <EventListenerModel>[];

  @override
  void addListener(EventListenerModel listener) {
    _listeners.removeWhere((existing) => existing.id == listener.id);
    _listeners.add(listener);
  }

  @override
  void dispose() {
    _listeners.clear();
  }

  void emit(BasicEventModel event) {
    final activeListeners = List<EventListenerModel>.from(_listeners);
    for (final listener in activeListeners) {
      if (listener.listensTo(event.eventType)) {
        listener.callback(event);
      }
    }
  }

  @override
  EventListenerModel? getListenerById(String listenerId) {
    for (final listener in _listeners) {
      if (listener.id == listenerId) {
        return listener;
      }
    }
    return null;
  }

  @override
  bool hasListener(String listenerId) => _listeners.any((listener) => listener.id == listenerId);

  @override
  List<EventListenerModel> get listeners => List<EventListenerModel>.unmodifiable(_listeners);

  @override
  void removeAllListeners() {
    _listeners.clear();
  }

  @override
  void removeListener(String listenerId) {
    _listeners.removeWhere((listener) => listener.id == listenerId);
  }

  @override
  void removeListeners(List<String> listenerIds) {
    _listeners.removeWhere((listener) => listenerIds.contains(listener.id));
  }
}

class QueuedAddItemSeparationUseCase extends AddItemSeparationUseCase {
  QueuedAddItemSeparationUseCase()
    : super(
        separateItemRepository: FakeBasicRepository<SeparateItemModel>(),
        separationItemRepository: FakeBasicRepository<SeparationItemModel>(),
        userSessionService: FakeUserSessionService(),
      );

  final List<Completer<Result<AddItemSeparationSuccess>>> pendingResponses =
      <Completer<Result<AddItemSeparationSuccess>>>[];
  int callCount = 0;

  @override
  Future<Result<AddItemSeparationSuccess>> call(AddItemSeparationParams params, {UserSystemModel? userSystem}) {
    callCount += 1;
    if (pendingResponses.isEmpty) {
      return Future<Result<AddItemSeparationSuccess>>.value(buildSuccess(params));
    }

    return pendingResponses.removeAt(0).future;
  }

  Result<AddItemSeparationSuccess> buildSuccess(AddItemSeparationParams params, {double? serverBalance}) {
    return Success(
      AddItemSeparationSuccess.create(
        createdSeparationItem: SeparationItemModel(
          codEmpresa: params.codEmpresa,
          codSepararEstoque: params.codSepararEstoque,
          item: params.itemSepararEstoque,
          sessionId: params.sessionId,
          situacao: ExpeditionItemSituation.separado,
          codCarrinhoPercurso: params.codCarrinhoPercurso,
          itemCarrinhoPercurso: params.itemCarrinhoPercurso,
          codSeparador: params.codSeparador,
          nomeSeparador: params.nomeSeparador,
          dataSeparacao: DateTime(2026, 5, 21, 10),
          horaSeparacao: '10:00:00',
          codProduto: params.codProduto,
          codUnidadeMedida: params.codUnidadeMedida,
          quantidade: params.quantidade,
        ),
        updatedSeparateItem: SeparateItemModel(
          codEmpresa: params.codEmpresa,
          codSepararEstoque: params.codSepararEstoque,
          item: params.itemSepararEstoque,
          origem: ExpeditionOrigem.separacaoEstoque,
          codOrigem: params.codSepararEstoque,
          codLocalArmazenagem: 1,
          codProduto: params.codProduto,
          codUnidadeMedida: params.codUnidadeMedida,
          quantidade: 10,
          quantidadeInterna: 10,
          quantidadeExterna: 0,
          quantidadeSeparacao: serverBalance ?? params.quantidade,
        ),
        addedQuantity: params.quantidade,
      ),
    );
  }
}

AddItemSeparationUseCase buildAddItemUseCase(FakeUserSessionService userSessionService) {
  return AddItemSeparationUseCase(
    separateItemRepository: FakeBasicRepository<SeparateItemModel>(),
    separationItemRepository: FakeBasicRepository<SeparationItemModel>(),
    userSessionService: userSessionService,
  );
}

SeparateItemUnitConversionsService buildUnitConversions() {
  return SeparateItemUnitConversionsService(
    repository: FakeConsultationRepository<SeparateItemUnidadeMedidaConsultationModel>(
      onSelect: (_) async => const <SeparateItemUnidadeMedidaConsultationModel>[],
    ),
  );
}

SaveSeparationCartUseCase buildSaveCartUseCase(FakeUserSessionService userSessionService) {
  return SaveSeparationCartUseCase(
    cartRouteInternshipRepository: FakeBasicRepository<ExpeditionCartRouteInternshipModel>(),
    separationItemConsultationRepository: FakeConsultationRepository<SeparationItemConsultationModel>(
      onSelect: (_) async => <SeparationItemConsultationModel>[],
    ),
    separateItemRepository: FakeConsultationRepository<SeparateItemConsultationModel>(
      onSelect: (_) async => <SeparateItemConsultationModel>[],
    ),
    separateProgressRepository: FakeConsultationRepository<SeparateProgressConsultationModel>(
      onSelect: (_) async => <SeparateProgressConsultationModel>[],
    ),
    repository: _FakeCartSave(),
    cartRepository: FakeBasicRepository<ExpeditionCartModel>(),
    userSessionService: userSessionService,
  );
}

class _Socket extends ChangeNotifier implements ISocketConnectionPort {
  bool paused = false;
  @override
  bool get isConnected => !paused;
  @override
  bool get isTrafficPaused => paused;
  @override
  void pauseForServerDisconnect() {
    paused = true;
    notifyListeners();
  }

  @override
  Future<void> reconnectAfterServerEnd() async {
    paused = false;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailedSave extends Fake implements SaveSeparationCartUseCase {
  _FailedSave(this.code);
  final String code;
  int calls = 0;
  @override
  Future<Result<SaveSeparationCartSuccess>> call(
    SaveSeparationCartParams params, {
    required ConfirmCartSave confirm,
  }) async {
    calls++;
    await confirm(1, 0);
    return Failure(BusinessFailure(code: code, message: 'Confira o carrinho.'));
  }
}

void main() {
  ExpeditionCartRouteInternshipConsultationModel buildCart({
    int codOrigem = 123,
    int codCarrinhoPercurso = 200,
    String item = '1',
    ExpeditionSituation situacao = ExpeditionSituation.separando,
  }) {
    return ExpeditionCartRouteInternshipConsultationModel(
      codEmpresa: 1,
      codCarrinhoPercurso: codCarrinhoPercurso,
      item: item,
      codPercursoEstagio: 1,
      origem: ExpeditionOrigem.separacaoEstoque,
      codOrigem: codOrigem,
      situacao: situacao,
      carrinhoAgrupador: Situation.inativo,
      codCarrinho: 100,
      nomeCarrinho: 'Carrinho 100',
      codigoBarrasCarrinho: 'BC100',
      ativo: Situation.ativo,
      codUsuarioInicio: 10,
      nomeUsuarioInicio: 'Usuario',
      dataInicio: DateTime(2026, 5, 6, 10),
      horaInicio: '10:00:00',
      codSetorEstoque: 1,
      nomeSetorEstoque: 'Setor 1',
    );
  }

  SeparateItemConsultationModel buildPendingItem({
    String item = '1',
    int codProduto = 1,
    int? codSetorEstoque = 1,
    double quantidadeSeparacao = 0,
  }) {
    return SeparateItemConsultationModel(
      codEmpresa: 1,
      codSepararEstoque: 123,
      item: item,
      origem: ExpeditionOrigem.separacaoEstoque,
      codOrigem: 123,
      codProduto: codProduto,
      nomeProduto: 'Produto $codProduto',
      ativo: Situation.ativo,
      codTipoProduto: 'P',
      codUnidadeMedida: 'UN',
      nomeUnidadeMedida: 'Unidade',
      codGrupoProduto: 1,
      nomeGrupoProduto: 'Grupo',
      codSetorEstoque: codSetorEstoque,
      nomeSetorEstoque: codSetorEstoque == null ? null : 'Setor $codSetorEstoque',
      endereco: 'A1',
      enderecoDescricao: 'A1',
      codLocalArmazenagem: 1,
      nomeLocaArmazenagem: 'Endereco',
      quantidade: 10,
      quantidadeInterna: 10,
      quantidadeExterna: 0,
      quantidadeSeparacao: quantidadeSeparacao,
      unidadeMedidas: const <SeparateItemUnidadeMedidaConsultationModel>[],
    );
  }

  UserSystemModel buildUserModel({int? codSetorEstoque = 1, int codUsuario = 10, Situation shelf = Situation.inativo}) {
    return UserSystemModel(
      codUsuario: codUsuario,
      nomeUsuario: 'Usuario',
      ativo: Situation.ativo,
      codEmpresa: 1,
      codSetorEstoque: codSetorEstoque,
      nomeSetorEstoque: codSetorEstoque == null ? null : 'Setor $codSetorEstoque',
      permiteSepararForaSequencia: Situation.ativo,
      visualizaTodasSeparacoes: Situation.ativo,
      expedicaoObrigaEscanearPrateleira: shelf,
      permiteConferirForaSequencia: Situation.inativo,
      visualizaTodasConferencias: Situation.inativo,
      permiteArmazenarForaSequencia: Situation.inativo,
      visualizaTodasArmazenagem: Situation.inativo,
      editaCarrinhoOutroUsuario: Situation.ativo,
      salvaCarrinhoOutroUsuario: Situation.ativo,
      excluiCarrinhoOutroUsuario: Situation.ativo,
      expedicaoEntregaBalcaoPreVenda: Situation.inativo,
    );
  }

  group('CardPickingViewModel', () {
    late FakeConsultationRepository<SeparateItemConsultationModel> repository;
    late FakeBasicRepository<ExpeditionSectorStockModel> sectorStockRepository;
    late FakeFiltersStorageService filtersStorage;
    late FakeUserSessionService userSessionService;
    late FakeSeparateCartInternshipEventRepository eventRepository;
    late CardPickingViewModel viewModel;
    late _Socket socket;

    late ActiveSeparations active;
    CardPickingViewModel createViewModel(SaveSeparationCartUseCase save) {
      active = ActiveSeparations();
      return CardPickingViewModel.withDependencies(
        active: active,
        socket: socket,
        repository: repository,
        sectorStockRepository: sectorStockRepository,
        filtersStorage: filtersStorage,
        addItemSeparationUseCase: buildAddItemUseCase(userSessionService),
        saveSeparationCartUseCase: save,
        userSessionService: userSessionService,
        cartEventRepository: eventRepository,
        shelfScanningService: ShelfScanningService(),
        stateManager: PickingStateManager(),
        cartValidationService: CartValidationService(repository: repository),
        unitConversions: buildUnitConversions(),
      );
    }

    setUp(() {
      repository = FakeConsultationRepository<SeparateItemConsultationModel>(
        onSelect: (_) async => <SeparateItemConsultationModel>[],
      );
      sectorStockRepository = FakeBasicRepository<ExpeditionSectorStockModel>();
      filtersStorage = FakeFiltersStorageService();
      userSessionService = FakeUserSessionService()
        ..session = AppUser(
          codLoginApp: 1,
          ativo: Situation.ativo,
          nome: 'Usuario',
          codUsuario: 10,
          userSystemModel: buildUserModel(),
        );
      eventRepository = FakeSeparateCartInternshipEventRepository();

      socket = _Socket();
      viewModel = createViewModel(buildSaveCartUseCase(userSessionService));
    });

    tearDown(() {
      viewModel.dispose();
      socket.dispose();
      eventRepository.dispose();
    });

    test('salvamento aguardando sincronização não continua após bloqueio e liberação', () async {
      viewModel.dispose();
      final save = _FailedSave('SAVE_UNCONFIRMED');
      viewModel = createViewModel(save);
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      const row = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 123,
        'Situacao': 'SEPARANDO',
        'Bloqueado': false,
        'SegundosRestantes': 0,
      };
      active.enableLock((_, _) async => CancellationStatus.parse(row), (_, _) {}, (_, _) {});
      final lock = active.lock!..connection(true);
      final saving = viewModel.saveCart(confirm: (_, _) async => true);
      lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
      await lock.refresh(1, 123);
      expect((await saving).isError(), isTrue);
      expect(save.calls, 0);
      expect(viewModel.isSavingCart, isFalse);
      expect(viewModel.isCartInSeparationStatus, isTrue);
    });

    test('bloqueio ERP suspende bipagem até a releitura confirmar liberação', () async {
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      const row = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 123,
        'Situacao': 'SEPARANDO',
        'Bloqueado': false,
        'SegundosRestantes': 0,
      };
      final response = Completer<CancellationStatus>();
      active.enableLock((_, _) => response.future, (_, _) {}, (_, _) {});
      final lock = active.lock!..connection(true);
      lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
      expect(viewModel.isCartInSeparationStatus, isFalse);
      final pending = lock.refresh(1, 123);
      expect(viewModel.isCartInSeparationStatus, isFalse);
      response.complete(CancellationStatus.parse(row));
      expect(await pending, isTrue);
      expect(viewModel.isCartInSeparationStatus, isTrue);
    });

    test('cancelamento ERP bloqueia o picking imediatamente e sobrevive à recarga antiga', () async {
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      void cancel(int company) => active.accept(
        SeparateConsultationModel.fromJson({
          'CodEmpresa': company,
          'CodSepararEstoque': 123,
          'DataEmissao': '2026-12-12',
          'Origem': 'OB',
          'Situacao': 'CANCELADA',
        }),
      );
      cancel(2);
      expect(viewModel.isCartInSeparationStatus, isTrue);
      cancel(1);
      expect(viewModel.isCartInSeparationStatus, isFalse);
      await viewModel.refresh();
      expect(viewModel.isCartInSeparationStatus, isFalse);
    });

    for (final code in ['SAVE_UNCONFIRMED', '50090', '50091', '50092', 'SAVE_CANCELLED']) {
      test('revalida saldo e respeita bloqueio de leitura após $code', () async {
        viewModel.dispose();
        final save = _FailedSave(code);
        viewModel = createViewModel(save);
        repository.onSelect = (_) async => [buildPendingItem()];
        await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
        repository.onSelect = (_) async => [buildPendingItem(codProduto: 8)];
        final refreshed = Completer<void>();
        viewModel.addListener(() {
          if (!refreshed.isCompleted && viewModel.items.firstOrNull?.codProduto == 8) refreshed.complete();
        });
        await viewModel.saveCart(confirm: (_, _) async => code != 'SAVE_CANCELLED');
        await refreshed.future.timeout(const Duration(seconds: 3));
        expect(save.calls, 1);
        expect(viewModel.items.first.codProduto, 8);
        expect(viewModel.isCartInSeparationStatus, code == 'SAVE_CANCELLED');
        await viewModel.retry();
        expect(viewModel.isCartInSeparationStatus, isTrue);
      });
    }

    for (final sector in [true, false]) {
      test('invalida mesmo usuário com alteração de ${sector ? "setor" : "prateleira"}', () async {
        await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
        final changed = sector ? buildUserModel(codSetorEstoque: 2) : buildUserModel(shelf: Situation.ativo);
        userSessionService.session = userSessionService.session!.copyWith(userSystemModel: changed);
        await viewModel.resyncVisibleDataSilently();
        expect(viewModel.operatorChanged, isTrue);
        expect(viewModel.isCartInSeparationStatus, isFalse);
        expect(await viewModel.verifyOperator(), isFalse);
      });
    }

    test('bloqueia releitura, bipagem e salvamento se o operador mudar durante a consulta', () async {
      repository.onSelect = (_) async => [buildPendingItem()];
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      expect(viewModel.isCartInSeparationStatus, isTrue);
      repository.onSelect = (_) async {
        userSessionService.session = AppUser(
          codLoginApp: 2,
          ativo: Situation.ativo,
          nome: 'Outro',
          codUsuario: 11,
          userSystemModel: buildUserModel(codUsuario: 11),
        );
        return [buildPendingItem()];
      };
      await viewModel.resyncVisibleDataSilently();
      expect(viewModel.operatorChanged, isTrue);
      expect(viewModel.isCartInSeparationStatus, isFalse);
      expect((await viewModel.addScannedItem(itemId: '1', quantity: StockShortageQuantity.one)).isSuccess, isFalse);
      expect(
        (await viewModel.saveCart(confirm: (_, _) async => fail('Não deve confirmar'))).exceptionOrNull(),
        isNotNull,
      );
      await viewModel.retry();
      expect(viewModel.hasError, isTrue);
    });

    test('notifica a tela reconstruída quando o salvamento termina com falha', () async {
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      final saving = <bool>[];
      viewModel.addListener(() => saving.add(viewModel.isSavingCart));
      final response = viewModel.saveCart(confirm: (_, _) async => false);
      expect(saving, contains(true));
      final rebuilt = <bool>[];
      viewModel.addListener(() => rebuilt.add(viewModel.isSavingCart));
      expect((await response).exceptionOrNull(), isNotNull);
      expect(rebuilt, contains(false));
    });

    test('F6 perdido durante queda requer releitura antes de editar e bloqueia nova queda', () async {
      viewModel.dispose();
      final open = buildCart(item: '00001');
      var current = open.copyWith(
        situacao: ExpeditionSituation.separado,
        dataFinalizacao: open.dataInicio,
        horaFinalizacao: '11:00:00',
        codUsuarioFinalizacao: 10,
      );
      var fail = false;
      final guard = CartEditGuard(FakeConsultationRepository(onSelect: (_) async => [current]), (key) async {
        if (fail) throw StateError('FN residual');
        return 'A' * 64;
      });
      viewModel = CardPickingViewModel.withDependencies(
        socket: socket,
        editGuard: guard,
        repository: repository,
        sectorStockRepository: sectorStockRepository,
        filtersStorage: filtersStorage,
        addItemSeparationUseCase: buildAddItemUseCase(userSessionService),
        saveSeparationCartUseCase: buildSaveCartUseCase(userSessionService),
        userSessionService: userSessionService,
        cartEventRepository: eventRepository,
        shelfScanningService: ShelfScanningService(),
        stateManager: PickingStateManager(),
        cartValidationService: CartValidationService(repository: repository),
        unitConversions: buildUnitConversions(),
      );

      await viewModel.initializeCart(current, userModel: buildUserModel());
      expect(viewModel.isCartInSeparationStatus, isFalse);
      socket.pauseForServerDisconnect();
      current = open;
      final pending = Completer<List<SeparateItemConsultationModel>>();
      final started = Completer<void>();
      final ready = Completer<void>();
      repository.onSelect = (_) {
        if (!started.isCompleted) started.complete();
        return pending.future;
      };
      viewModel.addListener(() {
        if (viewModel.isCartInSeparationStatus && !ready.isCompleted) ready.complete();
      });
      await socket.reconnectAfterServerEnd();
      await started.future;
      expect(viewModel.isCartInSeparationStatus, isFalse);
      expect(viewModel.isRevalidatingCart, isTrue);
      pending.complete([]);
      await ready.future;
      expect(viewModel.isCartInSeparationStatus, isTrue);
      expect(viewModel.isRevalidatingCart, isFalse);
      for (final silent in [true, false]) {
        final old = Completer<List<SeparateItemConsultationModel>>();
        final fetching = Completer<void>();
        repository.onSelect = (_) {
          fetching.complete();
          return old.future;
        };
        final stale = silent ? viewModel.resyncVisibleDataSilently() : viewModel.refresh();
        await fetching.future;
        repository.onSelect = (_) async => [];
        await viewModel.refresh();
        expect(viewModel.isCartInSeparationStatus, isTrue);
        old.completeError(StateError('falha antiga'));
        await stale;
        expect(viewModel.hasError, isFalse);
        expect(viewModel.isCartInSeparationStatus, isTrue);
      }
      eventRepository.emit(
        BasicEventModel.create(
          eventType: Event.update,
          data: {
            'Mutation': [],
            'BulkSeparation': {'CodEmpresa': open.codEmpresa, 'CodSepararEstoque': open.codOrigem, 'CodCarrinho': 999},
          },
        ),
      );
      expect(viewModel.isCartInSeparationStatus, isFalse);
      socket.pauseForServerDisconnect();
      expect(viewModel.isCartInSeparationStatus, isFalse);
      fail = true;
      await socket.reconnectAfterServerEnd();
      await Future<void>.delayed(Duration.zero);
      expect(viewModel.isCartInSeparationStatus, isFalse);
      expect(viewModel.hasError, isTrue);
      expect(viewModel.isRevalidatingCart, isFalse);
    });

    test('should cancel pending resync and block new reads until manual reconnect', () async {
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      final before = repository.selectCallCount;
      eventRepository.emit(
        BasicEventModel(
          timestamp: DateTime.now(),
          eventType: Event.update,
          data: {
            'Mutation': [buildCart().toJson()],
          },
        ),
      );
      socket.pauseForServerDisconnect();
      await Future<void>.delayed(const Duration(milliseconds: 450));
      await viewModel.resyncVisibleDataSilently();
      expect(repository.selectCallCount, before);
      await socket.reconnectAfterServerEnd();
      await viewModel.resyncVisibleDataSilently();
      expect(repository.selectCallCount, greaterThan(before));
    });

    test('should acknowledge balance only after the active cart reloads', () async {
      final cart = buildCart();
      await viewModel.initializeCart(cart, userModel: buildUserModel());
      final refresh = eventRepository.listeners.firstWhere((l) => l.refreshBalance != null).refreshBalance!;
      final before = repository.selectCallCount;
      await refresh(cart.codEmpresa + 1, cart.codOrigem);
      expect(repository.selectCallCount, before);
      repository.onSelect = (_) async => throw StateError('offline');
      await expectLater(refresh(cart.codEmpresa, cart.codOrigem), throwsStateError);
      repository.onSelect = (_) async => [buildPendingItem(item: '1', codProduto: 1)];
      await refresh(cart.codEmpresa, cart.codOrigem);
      expect(viewModel.items.single.codProduto, 1);
    });

    test('resyncVisibleDataSilently updates items without entering loading state', () async {
      final cart = buildCart();
      final firstItem = buildPendingItem(item: '1', codProduto: 1);
      final secondItem = buildPendingItem(item: '2', codProduto: 2);

      var callCount = 0;
      repository.onSelect = (_) async {
        callCount += 1;
        if (callCount <= 2) {
          return <SeparateItemConsultationModel>[firstItem];
        }
        return <SeparateItemConsultationModel>[firstItem, secondItem];
      };

      await viewModel.initializeCart(cart, userModel: buildUserModel());
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.items, hasLength(1));

      await viewModel.resyncVisibleDataSilently();

      expect(viewModel.isLoading, isFalse);
      expect(viewModel.items, hasLength(2));
    });

    test('cart event for current cart triggers authoritative resync even when status is unchanged', () async {
      final cart = buildCart(situacao: ExpeditionSituation.separando);
      final firstItem = buildPendingItem(item: '1', codProduto: 1);
      final secondItem = buildPendingItem(item: '2', codProduto: 2);

      var callCount = 0;
      repository.onSelect = (_) async {
        callCount += 1;
        if (callCount <= 2) {
          return <SeparateItemConsultationModel>[firstItem];
        }
        return <SeparateItemConsultationModel>[firstItem, secondItem];
      };

      await viewModel.initializeCart(cart, userModel: buildUserModel());

      eventRepository.emit(
        BasicEventModel(
          timestamp: DateTime.now(),
          eventType: Event.update,
          data: <String, dynamic>{
            'Mutation': <Map<String, dynamic>>[buildCart().toJson()],
          },
        ),
      );

      // Aguarda a janela de debounce do resync (400ms) e o trabalho async
      // subsequente do resync concluir.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(viewModel.items, hasLength(2));
      expect(viewModel.hasCartStatusChanged, isFalse);
      expect(repository.selectCallCount, 4);
    });

    test('retry preserves the current user context when reloading items', () async {
      final cart = buildCart();
      final allowedItem = buildPendingItem(item: '1', codProduto: 1, codSetorEstoque: 1);
      final hiddenItem = buildPendingItem(item: '2', codProduto: 2, codSetorEstoque: 99);

      repository.onSelect = (queryBuilder) async {
        final hasUserSector = queryBuilder.params.any(
          (param) => param.key == 'CodSetorEstoque' && param.operator == 'IN' && (param.value as List).contains(1),
        );
        final hasNullSector = queryBuilder.params.any(
          (param) => param.key == 'CodSetorEstoque' && param.operator == 'IS NULL',
        );
        if (hasUserSector || hasNullSector) {
          return hasUserSector ? <SeparateItemConsultationModel>[allowedItem] : <SeparateItemConsultationModel>[];
        }
        return <SeparateItemConsultationModel>[allowedItem, hiddenItem];
      };

      await viewModel.initializeCart(cart, userModel: buildUserModel(codSetorEstoque: 1));
      expect(viewModel.items, hasLength(1));
      expect(viewModel.items.first.codProduto, 1);

      await viewModel.retry();

      expect(viewModel.items, hasLength(1));
      expect(viewModel.items.first.codProduto, 1);
    });

    test('updatePickedQuantityWithSync rejects quantity reductions that cannot be persisted', () async {
      final cart = buildCart();
      final item = buildPendingItem(item: '1', codProduto: 1);

      repository.onSelect = (_) async => <SeparateItemConsultationModel>[item];

      await viewModel.initializeCart(cart, userModel: buildUserModel());
      viewModel.updatePickedQuantity(item.item, 5);

      final result = await viewModel.updatePickedQuantityWithSync(item.item, 3);

      expect(result.isSuccess, isFalse);
      expect(result.message, contains('não é suportada'));
      expect(viewModel.getPickedQuantity(item.item), 5);
    });

    test('should reload all sectors when operator has sector zero', () async {
      repository.onSelect = (query) async {
        expect(query.params.any((p) => p.key == 'CodSetorEstoque'), isFalse);
        return [buildPendingItem(item: '1', codProduto: 1, codSetorEstoque: 9)];
      };
      final user = buildUserModel(codSetorEstoque: 0);
      userSessionService.session = userSessionService.session!.copyWith(userSystemModel: user);
      await viewModel.initializeCart(buildCart(), userModel: user);
      expect(viewModel.operatorChanged, isFalse);
      expect(viewModel.items.single.codSetorEstoque, 9);
    });

    test('user-sector reload pushes sector filtering to the server query', () async {
      final cart = buildCart();
      final item = buildPendingItem(item: '1', codProduto: 1, codSetorEstoque: 1);
      final capturedWheres = <String>[];

      repository.onSelect = (queryBuilder) async {
        capturedWheres.add(queryBuilder.buildSqlWhere());
        return <SeparateItemConsultationModel>[item];
      };

      await viewModel.initializeCart(cart, userModel: buildUserModel(codSetorEstoque: 1));

      expect(capturedWheres, contains('CodEmpresa = 1 AND CodSepararEstoque = 123 AND CodSetorEstoque IN (1,0)'));
      expect(capturedWheres, contains('CodEmpresa = 1 AND CodSepararEstoque = 123 AND CodSetorEstoque IS NULL'));
      expect(viewModel.items, hasLength(1));
    });

    for (final balance in [7.0, 5.0, 6.9999, null]) {
      test('reconcilia prévia de 7 físicos e 3 faltantes com saldo do servidor $balance', () async {
        final queuedAddUseCase = QueuedAddItemSeparationUseCase();
        final response = Completer<Result<AddItemSeparationSuccess>>();
        queuedAddUseCase.pendingResponses.add(response);
        viewModel.dispose();
        viewModel = CardPickingViewModel.withDependencies(
          repository: repository,
          sectorStockRepository: sectorStockRepository,
          filtersStorage: filtersStorage,
          addItemSeparationUseCase: queuedAddUseCase,
          saveSeparationCartUseCase: buildSaveCartUseCase(userSessionService),
          userSessionService: userSessionService,
          validateSocketState: () => SocketValidationResult.success('abcd12345678'),
          cartEventRepository: eventRepository,
          shelfScanningService: ShelfScanningService(),
          stateManager: PickingStateManager(),
          cartValidationService: CartValidationService(repository: repository),
          unitConversions: buildUnitConversions(),
        );

        userSessionService.session = AppUser(
          codLoginApp: 1,
          ativo: Situation.ativo,
          nome: 'Usuario',
          codUsuario: 10,
          userSystemModel: buildUserModel(),
        );

        final first = SeparateItemConsultationModel.fromJson(
          buildPendingItem(quantidadeSeparacao: 6).copyWith(quantidadeFaltaEstoque: 3).toJson(),
        );
        final second = buildPendingItem(item: '2');
        repository.onSelect = (_) async => [first, second];
        await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
        expect(viewModel.maxQuantityForNextItem.numeric, 1);
        expect(viewModel.isItemCompleted(first.item), isFalse);

        final result = await viewModel.addScannedItem(itemId: first.item, quantity: StockShortageQuantity.one);
        expect(result.isSuccess, isTrue);
        expect(viewModel.getPickedQuantity(first.item), 7);
        expect(viewModel.isItemCompleted(first.item), isTrue);
        expect(viewModel.nextItem?.item, second.item);
        expect(viewModel.maxQuantityForNextItem.numeric, 10);
        expect(viewModel.isItemCompleted(second.item), isFalse);

        final excess = await viewModel.addScannedItem(itemId: first.item, quantity: StockShortageQuantity.one);
        expect(excess.isSuccess, isFalse);
        final editedExcess = await viewModel.updatePickedQuantityWithSync(first.item, 8);
        expect(editedExcess.isSuccess, isFalse);
        expect(queuedAddUseCase.callCount, 1);

        response.complete(
          balance == null
              ? Failure(DataFailure(message: 'Falha de sincronização'))
              : queuedAddUseCase.buildSuccess(_buildAddParamsForItem(first), serverBalance: balance),
        );
        await Future<void>.delayed(Duration.zero);
        expect(viewModel.getPickedQuantity(first.item), balance ?? 6);
        expect(viewModel.isItemCompleted(first.item), balance == 7);
        expect(viewModel.nextItem?.item, balance == 7 ? second.item : first.item);
      });
    }

    test('switching scanned items does not wait for pending operations or trigger a full refresh', () async {
      final queuedAddUseCase = QueuedAddItemSeparationUseCase();
      final firstPendingResponse = Completer<Result<AddItemSeparationSuccess>>();
      final secondPendingResponse = Completer<Result<AddItemSeparationSuccess>>();
      queuedAddUseCase.pendingResponses.addAll(<Completer<Result<AddItemSeparationSuccess>>>[
        firstPendingResponse,
        secondPendingResponse,
      ]);

      viewModel.dispose();
      viewModel = CardPickingViewModel.withDependencies(
        repository: repository,
        sectorStockRepository: sectorStockRepository,
        filtersStorage: filtersStorage,
        addItemSeparationUseCase: queuedAddUseCase,
        saveSeparationCartUseCase: buildSaveCartUseCase(userSessionService),
        userSessionService: userSessionService,
        validateSocketState: () => SocketValidationResult.success('abcd12345678'),
        cartEventRepository: eventRepository,
        shelfScanningService: ShelfScanningService(),
        stateManager: PickingStateManager(),
        cartValidationService: CartValidationService(repository: repository),
        unitConversions: buildUnitConversions(),
      );

      userSessionService.session = AppUser(
        codLoginApp: 1,
        ativo: Situation.ativo,
        nome: 'Usuario',
        codUsuario: 10,
        userSystemModel: buildUserModel(),
      );

      final cart = buildCart();
      final firstItem = buildPendingItem(item: '1', codProduto: 1);
      final secondItem = buildPendingItem(item: '2', codProduto: 2);
      repository.onSelect = (_) async => <SeparateItemConsultationModel>[firstItem, secondItem];

      await viewModel.initializeCart(cart, userModel: buildUserModel());
      expect(repository.selectCallCount, equals(2));

      final firstResult = await viewModel.addScannedItem(itemId: firstItem.item, quantity: StockShortageQuantity.one);
      expect(firstResult.isSuccess, isTrue);

      final secondResult = await viewModel
          .addScannedItem(itemId: secondItem.item, quantity: StockShortageQuantity.one)
          .timeout(const Duration(milliseconds: 100));

      expect(secondResult.isSuccess, isTrue);
      expect(repository.selectCallCount, equals(2));
      expect(queuedAddUseCase.callCount, equals(2));
      expect(viewModel.getPickedQuantity(firstItem.item), equals(1));
      expect(viewModel.getPickedQuantity(secondItem.item), equals(1));

      firstPendingResponse.complete(queuedAddUseCase.buildSuccess(_buildAddParamsForItem(firstItem)));
      secondPendingResponse.complete(queuedAddUseCase.buildSuccess(_buildAddParamsForItem(secondItem)));
      await Future<void>.delayed(Duration.zero);
    });

    test('should leave loading and allow retry when the item query fails', () async {
      repository.onSelect = (_) async => throw DataFailure(message: 'Servidor indisponível. Tente novamente.');
      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.hasError, isTrue);
      expect(viewModel.errorMessage, contains('Servidor indisponível'));

      repository.onSelect = (_) async => <SeparateItemConsultationModel>[];
      await viewModel.retry();
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.hasError, isFalse);
    });

    test('initializeCart mostra erro claro quando conversoes falham', () async {
      viewModel.dispose();
      viewModel = CardPickingViewModel.withDependencies(
        repository: repository,
        sectorStockRepository: sectorStockRepository,
        filtersStorage: filtersStorage,
        addItemSeparationUseCase: buildAddItemUseCase(userSessionService),
        saveSeparationCartUseCase: buildSaveCartUseCase(userSessionService),
        userSessionService: userSessionService,
        cartEventRepository: eventRepository,
        shelfScanningService: ShelfScanningService(),
        stateManager: PickingStateManager(),
        cartValidationService: CartValidationService(repository: repository),
        unitConversions: SeparateItemUnitConversionsService(
          repository: FakeConsultationRepository<SeparateItemUnidadeMedidaConsultationModel>(
            onSelect: (_) async => throw Exception('socket caiu'),
          ),
        ),
      );

      repository.onSelect = (_) async => <SeparateItemConsultationModel>[buildPendingItem()];

      await viewModel.initializeCart(buildCart(), userModel: buildUserModel());

      expect(viewModel.hasError, isTrue);
      expect(viewModel.errorMessage, contains('unidades de medida'));
    });

    test('initializeCart nao busca conversoes quando o carrinho nao esta em separacao', () async {
      viewModel.dispose();
      var unitSelectCount = 0;
      viewModel = CardPickingViewModel.withDependencies(
        repository: repository,
        sectorStockRepository: sectorStockRepository,
        filtersStorage: filtersStorage,
        addItemSeparationUseCase: buildAddItemUseCase(userSessionService),
        saveSeparationCartUseCase: buildSaveCartUseCase(userSessionService),
        userSessionService: userSessionService,
        cartEventRepository: eventRepository,
        shelfScanningService: ShelfScanningService(),
        stateManager: PickingStateManager(),
        cartValidationService: CartValidationService(repository: repository),
        unitConversions: SeparateItemUnitConversionsService(
          repository: FakeConsultationRepository<SeparateItemUnidadeMedidaConsultationModel>(
            onSelect: (_) async {
              unitSelectCount += 1;
              throw StateError('conversoes nao deveriam ser consultadas');
            },
          ),
        ),
      );

      repository.onSelect = (_) async => <SeparateItemConsultationModel>[buildPendingItem()];

      await viewModel.initializeCart(buildCart(situacao: ExpeditionSituation.separado), userModel: buildUserModel());

      expect(viewModel.hasError, isFalse);
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.isCartInSeparationStatus, isFalse);
      expect(unitSelectCount, 0);
    });
  });
}

AddItemSeparationParams _buildAddParamsForItem(SeparateItemConsultationModel item) {
  return AddItemSeparationParams(
    codEmpresa: item.codEmpresa,
    codSepararEstoque: item.codSepararEstoque,
    sessionId: 'abcd12345678',
    codCarrinhoPercurso: 200,
    itemCarrinhoPercurso: '1',
    itemSepararEstoque: item.item,
    codSeparador: 10,
    nomeSeparador: 'Usuario',
    codProduto: item.codProduto,
    codUnidadeMedida: item.codUnidadeMedida,
    quantidade: 1,
  );
}

class _FakeCartSave extends Fake implements ICartSaveRepository {}
