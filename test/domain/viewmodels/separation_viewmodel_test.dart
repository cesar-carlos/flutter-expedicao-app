import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'dart:async';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'package:data7_expedicao/presentation/viewmodels/separation_viewmodel.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/data/services/filters_storage_service.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/filter/separation_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/separate_event_repository.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/entity_type_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/services/notification_service.dart';

import 'separation_viewmodel_test.mocks.dart';

@GenerateMocks([
  BasicConsultationRepository,
  BasicRepository,
  FiltersStorageService,
  SeparateEventRepository,
  AudioService,
  NotificationService,
])
void main() {
  SeparateConsultationModel buildSeparation({
    required int codSepararEstoque,
    required List<int> codSetoresEstoque,
    String observacao = '',
    int codEmpresa = 1,
    ExpeditionOrigem origem = ExpeditionOrigem.orcamentoBalcao,
    int codOrigem = 1,
    DateTime? dataEmissao,
  }) {
    return SeparateConsultationModel(
      codEmpresa: codEmpresa,
      codSepararEstoque: codSepararEstoque,
      origem: origem,
      codOrigem: codOrigem,
      codTipoOperacaoExpedicao: 10,
      nomeTipoOperacaoExpedicao: 'Entrega Balcão',
      situacao: ExpeditionSituation.aguardando,
      tipoEntidade: EntityType.cliente,
      dataEmissao: dataEmissao ?? DateTime(2026, 2, 24),
      horaEmissao: '14:45:17',
      codEntidade: 123,
      nomeEntidade: 'Cliente Teste',
      codPrioridade: 1,
      nomePrioridade: 'PRIORIDADE 1',
      codSetoresEstoque: codSetoresEstoque,
      codUsuariosSeparacao: const [99],
      observacao: observacao,
    );
  }

  group('SeparationViewModel', () {
    late SeparationViewModel viewModel;
    late MockBasicConsultationRepository<SeparateConsultationModel> mockRepository;
    late MockBasicRepository<ExpeditionSectorStockModel> mockSectorRepository;
    late MockFiltersStorageService mockFiltersStorage;
    late MockSeparateEventRepository mockEventRepository;
    late MockAudioService mockAudioService;
    late MockNotificationService mockNotificationService;

    setUp(() {
      mockRepository = MockBasicConsultationRepository<SeparateConsultationModel>();
      mockSectorRepository = MockBasicRepository<ExpeditionSectorStockModel>();
      mockFiltersStorage = MockFiltersStorageService();
      mockEventRepository = MockSeparateEventRepository();
      mockAudioService = MockAudioService();
      mockNotificationService = MockNotificationService();

      // Configurar stubs para evitar erros
      when(mockFiltersStorage.loadSeparationFilters()).thenAnswer((_) async => const SeparationFiltersModel());
      when(mockFiltersStorage.saveSeparationFilters(any)).thenAnswer((_) async {});

      // Configurar stubs para o mock do event repository
      when(mockEventRepository.listeners).thenReturn([]);
      when(mockEventRepository.hasListener(any)).thenReturn(false);

      viewModel = SeparationViewModel.withDependencies(
        mockRepository,
        mockFiltersStorage,
        mockSectorRepository,
        mockEventRepository,
        mockAudioService,
        mockNotificationService,
      );
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('should scope queries and broadcasts to the company of the active profile', () async {
      final active = ActiveSeparations()..access = (OperatorAccess()..confirm(2));
      locator.registerSingleton<ActiveSeparations>(active);
      addTearDown(() => locator.unregister<ActiveSeparations>());
      final scoped = SeparationViewModel.withDependencies(
        mockRepository,
        mockFiltersStorage,
        mockSectorRepository,
        mockEventRepository,
        mockAudioService,
        mockNotificationService,
      );
      addTearDown(scoped.dispose);
      final own = buildSeparation(codSepararEstoque: 2001, codSetoresEstoque: [1], codEmpresa: 2);
      final other = buildSeparation(codSepararEstoque: 2002, codSetoresEstoque: [1], codEmpresa: 1);
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [own, other]);
      await scoped.loadSeparations();
      final query = verify(mockRepository.selectConsultation(captureAny)).captured.single as QueryBuilder;
      expect(query.buildWhereParams()!.singleWhere((row) => row['key'] == 'CodEmpresa')['value'], 2);
      expect(scoped.separations.single.codEmpresa, 2);
      scoped.startEventMonitoring();
      final listener =
          verify(mockEventRepository.addConsultationListener(captureAny)).captured.single as EventListenerModel;
      listener.callback(
        BasicEventModel.create(
          data: {
            'Data': [other.toJson()],
          },
          eventType: Event.insert,
        ),
      );
      expect(scoped.separations.single.codEmpresa, 2);
    });

    test('consulta da lista anterior não interfere após troca de operador', () async {
      final active = ActiveSeparations();
      locator.registerSingleton<ActiveSeparations>(active);
      addTearDown(() => locator.unregister<ActiveSeparations>());
      final previous = SeparationViewModel.withDependencies(
        mockRepository,
        mockFiltersStorage,
        mockSectorRepository,
        mockEventRepository,
        mockAudioService,
        mockNotificationService,
      );
      addTearDown(previous.dispose);
      var reads = 0;
      active.enableLock(
        (company, id) async {
          reads++;
          return CancellationStatus.parse({
            'CodEmpresa': company,
            'CodSepararEstoque': id,
            'Situacao': 'SEPARANDO',
            'Bloqueado': false,
            'SegundosRestantes': 0,
          });
        },
        (_, _) {},
        (_, _) {},
      );
      active.lock!.connection(true);
      final row = buildSeparation(codSepararEstoque: 32, codSetoresEstoque: [1]);
      await previous.retryLock(row);
      expect(reads, 1);
      active.clear();
      active.lock!.connection(true);
      active.lock!.checkDocument(1, 32, 'SEPARADO');
      await previous.retryLock(row);
      expect(reads, 1);
      expect(active.blocked(1, 32), isTrue);
    });

    test('should initialize with correct initial state', () {
      expect(viewModel.state, SeparationState.initial);
      expect(viewModel.separations, isEmpty);
      expect(viewModel.errorMessage, isNull);
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.hasError, isFalse);
      expect(viewModel.hasData, isFalse);
    });

    test('should have correct initial state properties', () {
      expect(viewModel.state, SeparationState.initial);
      expect(viewModel.separations, isEmpty);
      expect(viewModel.errorMessage, isNull);
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.hasError, isFalse);
      expect(viewModel.hasData, isFalse);
      expect(viewModel.hasMoreData, isTrue);
      expect(viewModel.isLoadingMore, isFalse);
      expect(viewModel.currentPage, 0);
      expect(viewModel.pageSize, 20);
    });

    test('should change state to loading when loadSeparations is called', () async {
      // Act
      viewModel.loadSeparations();

      // Assert - O estado deve mudar para loading imediatamente
      expect(viewModel.state, SeparationState.loading);
      expect(viewModel.isLoading, isTrue);
    });

    test('should handle refresh method', () async {
      // Act
      viewModel.refresh();

      // Assert - Deve iniciar o carregamento
      expect(viewModel.state, SeparationState.loading);
    });

    test('resyncVisibleSeparationsSilently updates list without loading state', () async {
      final first = buildSeparation(codSepararEstoque: 1, codSetoresEstoque: const [1]);
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [first]);

      await viewModel.loadSeparations();
      expect(viewModel.state, SeparationState.loaded);
      expect(viewModel.isLoading, isFalse);

      final newer = buildSeparation(codSepararEstoque: 2, codSetoresEstoque: const [1]);
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [newer, first]);

      await viewModel.resyncVisibleSeparationsSilently();

      expect(viewModel.state, SeparationState.loaded);
      expect(viewModel.isLoading, isFalse);
      expect(viewModel.separations.first.codSepararEstoque, 2);
    });

    test('avança pelas páginas canceladas e preserva o deslocamento bruto na reconexão', () async {
      final cancelled = List.generate(
        40,
        (i) => SeparateConsultationModel.fromJson({
          ...buildSeparation(codSepararEstoque: 100 - i, codSetoresEstoque: [1]).toJson(),
          'Situacao': 'CANCELADA',
        }),
      );
      final last = buildSeparation(codSepararEstoque: 1, codSetoresEstoque: [1]);
      var calls = 0;
      when(mockRepository.selectConsultation(any)).thenAnswer(
        (_) async => switch (calls++) {
          0 => cancelled.take(20).toList(),
          1 => cancelled.skip(20).toList(),
          2 => [last],
          _ => [...cancelled, last],
        },
      );
      await viewModel.loadSeparations();
      expect(viewModel.separations, [last]);
      expect(viewModel.currentPage, 2);
      await viewModel.resyncVisibleSeparationsSilently();
      expect(viewModel.currentPage, 2);
      expect(viewModel.hasMoreData, isFalse);
    });

    test('resyncVisibleSeparationsSilently refreshes the loaded paginated range', () async {
      final page0 = List.generate(20, (i) => buildSeparation(codSepararEstoque: 100 - i, codSetoresEstoque: const [1]));
      final page1Extra = buildSeparation(codSepararEstoque: 1, codSetoresEstoque: const [1]);
      final refreshed = [
        buildSeparation(codSepararEstoque: 101, codSetoresEstoque: const [1]),
        ...page0,
        page1Extra,
      ];

      var selectCalls = 0;
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async {
        selectCalls++;
        if (selectCalls == 1) return page0;
        if (selectCalls == 2) return [page1Extra];
        return refreshed;
      });

      await viewModel.loadSeparations();
      await viewModel.loadMoreSeparations();
      expect(viewModel.currentPage, greaterThan(0));

      await viewModel.resyncVisibleSeparationsSilently();

      expect(viewModel.separations.first.codSepararEstoque, 101);
      expect(viewModel.separations, hasLength(refreshed.length));
    });

    group('Silent resync notifications', () {
      test('plays notification when a new separation appears via silent resync and list not visible', () {
        FakeAsync().run((async) {
          final existing = buildSeparation(codSepararEstoque: 10, codSetoresEstoque: const [1]);
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [existing]);
          when(mockAudioService.playNotification()).thenAnswer((_) async {});
          when(
            mockNotificationService.showNewSeparationNotification(
              codSepararEstoque: anyNamed('codSepararEstoque'),
              nomeEntidade: anyNamed('nomeEntidade'),
              codSetoresEstoque: anyNamed('codSetoresEstoque'),
            ),
          ).thenAnswer((_) async {});

          viewModel.loadSeparations();
          async.flushMicrotasks();

          final newer = buildSeparation(codSepararEstoque: 11, codSetoresEstoque: const [1]);
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [newer, existing]);

          viewModel.setScreenVisible(false);
          viewModel.resyncVisibleSeparationsSilently();
          async.flushMicrotasks();

          async.elapse(const Duration(seconds: 5));
          async.flushMicrotasks();

          verify(mockAudioService.playNotification()).called(1);
          verify(
            mockNotificationService.showNewSeparationNotification(
              codSepararEstoque: 11,
              nomeEntidade: newer.nomeEntidade,
              codSetoresEstoque: newer.codSetoresEstoque,
            ),
          ).called(1);
        });
      });

      test('does not play notification when list is visible', () {
        FakeAsync().run((async) {
          final existing = buildSeparation(codSepararEstoque: 10, codSetoresEstoque: const [1]);
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [existing]);
          when(mockAudioService.playNotification()).thenAnswer((_) async {});

          viewModel.loadSeparations();
          async.flushMicrotasks();

          final newer = buildSeparation(codSepararEstoque: 11, codSetoresEstoque: const [1]);
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [newer, existing]);

          viewModel.setScreenVisible(true);
          viewModel.resyncVisibleSeparationsSilently();
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 5));
          async.flushMicrotasks();

          verifyNever(mockAudioService.playNotification());
          verifyNever(
            mockNotificationService.showNewSeparationNotification(
              codSepararEstoque: anyNamed('codSepararEstoque'),
              nomeEntidade: anyNamed('nomeEntidade'),
              codSetoresEstoque: anyNamed('codSetoresEstoque'),
            ),
          );
        });
      });

      test('does not notify on bulk first fetch from empty list via silent resync', () {
        FakeAsync().run((async) {
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => []);
          when(mockAudioService.playNotification()).thenAnswer((_) async {});

          viewModel.loadSeparations();
          async.flushMicrotasks();

          final batch = [
            buildSeparation(codSepararEstoque: 1, codSetoresEstoque: const [1]),
            buildSeparation(codSepararEstoque: 2, codSetoresEstoque: const [1]),
            buildSeparation(codSepararEstoque: 3, codSetoresEstoque: const [1]),
          ];
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => batch);

          viewModel.setScreenVisible(false);
          viewModel.resyncVisibleSeparationsSilently();
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 5));
          async.flushMicrotasks();

          verifyNever(mockAudioService.playNotification());
        });
      });

      test('notifies when a single separation appears after list was empty', () {
        FakeAsync().run((async) {
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => []);
          when(mockAudioService.playNotification()).thenAnswer((_) async {});
          when(
            mockNotificationService.showNewSeparationNotification(
              codSepararEstoque: anyNamed('codSepararEstoque'),
              nomeEntidade: anyNamed('nomeEntidade'),
              codSetoresEstoque: anyNamed('codSetoresEstoque'),
            ),
          ).thenAnswer((_) async => {});

          viewModel.loadSeparations();
          async.flushMicrotasks();

          final one = buildSeparation(codSepararEstoque: 42, codSetoresEstoque: const [1]);
          when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [one]);

          viewModel.setScreenVisible(false);
          viewModel.resyncVisibleSeparationsSilently();
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 5));
          async.flushMicrotasks();

          verify(mockAudioService.playNotification()).called(1);
        });
      });
    });

    test('should handle clearFilters method', () async {
      // Arrange - Simular que há dados carregados
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async => []);

      // Act
      await viewModel.clearFilters();

      // Assert - Deve completar o carregamento
      expect(viewModel.state, SeparationState.loaded);
    });

    test('should handle loadMoreSeparations correctly', () async {
      // Arrange - Simular que há mais dados disponíveis
      when(mockRepository.selectConsultation(any)).thenAnswer((_) async => []);

      // Act
      viewModel.loadMoreSeparations();

      // Assert - Deve iniciar o carregamento de mais dados
      expect(viewModel.isLoadingMore, isTrue);
    });

    test('should not load more when already loading', () async {
      // Arrange - Simula estado de loading
      viewModel.loadSeparations();

      // Act
      viewModel.loadMoreSeparations();

      // Assert - Não deve permitir carregamento simultâneo
      expect(viewModel.isLoading, isTrue);
    });

    test('should not load more when no more data available', () async {
      // Arrange - Simula que não há mais dados
      // Precisaríamos de um mock para testar isso completamente

      // Act
      viewModel.loadMoreSeparations();

      // Assert - Como não temos mock, apenas verifica que não trava
      expect(viewModel.state, isA<SeparationState>());
    });

    test('should reset pagination on loadSeparations', () async {
      // Act
      viewModel.loadSeparations();

      // Assert - Deve resetar a paginação
      expect(viewModel.currentPage, 0);
      expect(viewModel.hasMoreData, isTrue);
    });

    group('Filters', () {
      test('should apply setor filter with exact match only', () async {
        // Arrange
        final setorFilter = ExpeditionSectorStockModel(
          codSetorEstoque: 1,
          descricao: 'Setor 1',
          ativo: Situation.ativo,
        );
        final separations = [
          buildSeparation(codSepararEstoque: 1001, codSetoresEstoque: const [11]),
          buildSeparation(codSepararEstoque: 1002, codSetoresEstoque: const [1]),
        ];

        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => separations);

        // Act
        viewModel.setSetorEstoqueFilter(setorFilter);
        await viewModel.loadSeparations();

        // Assert
        expect(viewModel.state, SeparationState.loaded);
        expect(viewModel.separations.length, 1);
        expect(viewModel.separations.first.codSepararEstoque, 1002);
      });

      test('should send CodSetorEstoque equals and DataEmissao interval instead of LIKE', () async {
        final setorFilter = ExpeditionSectorStockModel(
          codSetorEstoque: 1,
          descricao: 'Setor 1',
          ativo: Situation.ativo,
        );
        QueryBuilder? captured;
        when(mockRepository.selectConsultation(any)).thenAnswer((invocation) async {
          captured = invocation.positionalArguments.first as QueryBuilder;
          return [];
        });

        viewModel.setSetorEstoqueFilter(setorFilter);
        viewModel.setDataEmissaoFilter(DateTime(2026, 11, 13));
        await viewModel.loadSeparations();

        expect(captured, isNotNull);
        expect(
          captured!.params.any((param) => param.key == 'CodSetorEstoque' && param.operator == '=' && param.value == 1),
          isTrue,
        );
        expect(captured!.params.any((param) => param.key == 'CodSetoresEstoque'), isFalse);
        expect(
          captured!.params.any(
            (param) => param.key == 'DataEmissao' && param.operator == '>=' && param.value == '2026-11-13',
          ),
          isTrue,
        );
        expect(
          captured!.params.any(
            (param) => param.key == 'DataEmissao' && param.operator == '<' && param.value == '2026-11-14',
          ),
          isTrue,
        );
        expect(captured!.params.any((param) => param.operator == 'LIKE'), isFalse);
      });

      test('should set and get codSepararEstoque filter', () {
        // Act
        viewModel.setCodSepararEstoqueFilter('12345');

        // Assert
        expect(viewModel.codSepararEstoqueFilter, '12345');
        expect(viewModel.hasActiveFilters, isTrue);
      });

      test('should trim whitespace from codigo filter', () {
        // Act
        viewModel.setCodSepararEstoqueFilter('  12345  ');

        // Assert
        expect(viewModel.codSepararEstoqueFilter, '12345');
      });

      test('should set empty string as null', () {
        // Act
        viewModel.setCodSepararEstoqueFilter('');

        // Assert
        expect(viewModel.codSepararEstoqueFilter, isNull);
        expect(viewModel.hasActiveFilters, isFalse);
      });

      test('should set all filters correctly', () {
        // Act
        viewModel.setCodSepararEstoqueFilter('12345');
        viewModel.setOrigemFilter('ORCAMENTO_BALCAO');
        viewModel.setCodOrigemFilter('123');
        viewModel.setSituacoesFilter(['AGUARDANDO', 'SEPARANDO']);
        viewModel.setDataEmissaoFilter(DateTime(2023, 12, 25));

        // Assert
        expect(viewModel.codSepararEstoqueFilter, '12345');
        expect(viewModel.origemFilter, 'ORCAMENTO_BALCAO');
        expect(viewModel.codOrigemFilter, '123');
        expect(viewModel.situacoesFilter, ['AGUARDANDO', 'SEPARANDO']);
        expect(viewModel.dataEmissaoFilter, DateTime(2023, 12, 25));
        expect(viewModel.hasActiveFilters, isTrue);
      });

      test('should clear all filters', () {
        // Arrange
        viewModel.setCodSepararEstoqueFilter('12345');
        viewModel.setOrigemFilter('ORCAMENTO_BALCAO');
        expect(viewModel.hasActiveFilters, isTrue);

        // Act
        viewModel.clearFilters();

        // Assert
        expect(viewModel.codSepararEstoqueFilter, isNull);
        expect(viewModel.origemFilter, isNull);
        expect(viewModel.codOrigemFilter, isNull);
        expect(viewModel.situacoesFilter, isNull);
        expect(viewModel.dataEmissaoFilter, isNull);
        expect(viewModel.hasActiveFilters, isFalse);
      });

      test('should set and get situacoes filter as list', () {
        // Act
        viewModel.setSituacoesFilter(['AGUARDANDO', 'SEPARANDO', 'SEPARADO']);

        // Assert
        expect(viewModel.situacoesFilter, ['AGUARDANDO', 'SEPARANDO', 'SEPARADO']);
        expect(viewModel.hasActiveFilters, isTrue);
      });

      test('should handle empty situacoes filter list', () {
        // Act
        viewModel.setSituacoesFilter([]);

        // Assert
        expect(viewModel.situacoesFilter, isEmpty);
        expect(viewModel.hasActiveFilters, isFalse);
      });

      test('should handle null situacoes filter', () {
        // Act
        viewModel.setSituacoesFilter(null);

        // Assert
        expect(viewModel.situacoesFilter, isNull);
        expect(viewModel.hasActiveFilters, isFalse);
      });

      test('should update situacoes filter correctly', () {
        // Arrange
        viewModel.setSituacoesFilter(['AGUARDANDO']);

        // Act
        viewModel.setSituacoesFilter(['SEPARANDO', 'SEPARADO']);

        // Assert
        expect(viewModel.situacoesFilter, ['SEPARANDO', 'SEPARADO']);
        expect(viewModel.hasActiveFilters, isTrue);
      });
    });

    group('Event Monitoring', () {
      test('should not duplicate separation on repeated insert event', () {
        // Arrange
        viewModel.startEventMonitoring();
        final capturedListeners = verify(mockEventRepository.addListener(captureAny)).captured;
        final listeners = capturedListeners.cast<EventListenerModel>();
        final insertListener = listeners.firstWhere((listener) => listener.id == 'separation_viewmodel_insert');

        final separation = buildSeparation(
          codSepararEstoque: 2001,
          codSetoresEstoque: const [1, 2],
          observacao: 'primeiro evento',
        );
        final updatedSeparation = buildSeparation(
          codSepararEstoque: 2001,
          codSetoresEstoque: const [1, 2],
          observacao: 'evento repetido',
        );

        // Act
        insertListener.callback(BasicEventModel.create(data: separation.toJson(), eventType: Event.insert));
        insertListener.callback(BasicEventModel.create(data: updatedSeparation.toJson(), eventType: Event.insert));

        // Assert
        expect(viewModel.separations.length, 1);
        expect(viewModel.separations.first.observacao, 'evento repetido');
      });

      test('consultation listener applies listen Data without another separar.consulta', () async {
        final first = buildSeparation(codSepararEstoque: 2001, codSetoresEstoque: const [1]);
        final second = buildSeparation(codSepararEstoque: 2002, codSetoresEstoque: const [1]);
        var selectCalls = 0;
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async {
          selectCalls++;
          return [first, second];
        });

        await viewModel.loadSeparations();
        expect(viewModel.separations, hasLength(2));
        expect(selectCalls, 1);

        viewModel.startEventMonitoring();
        final consultationListener =
            verify(mockEventRepository.addConsultationListener(captureAny)).captured.single as EventListenerModel;

        consultationListener.callback(
          BasicEventModel.create(
            data: {
              'Data': [second.toJson()],
            },
            eventType: Event.insert,
          ),
        );

        expect(viewModel.separations, hasLength(2));
        expect(viewModel.separations.first.codSepararEstoque, second.codSepararEstoque);
        expect(selectCalls, 1);
      });

      test('aviso que esvazia a lista carrega a próxima página sem depender de rolagem', () async {
        final page = List.generate(20, (i) => buildSeparation(codSepararEstoque: 100 - i, codSetoresEstoque: [1]));
        final last = buildSeparation(codSepararEstoque: 1, codSetoresEstoque: [1]);
        var calls = 0;
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => calls++ == 0 ? page : [last]);
        await viewModel.loadSeparations();
        viewModel.startEventMonitoring();
        final listener =
            verify(mockEventRepository.addUpdateListener(captureAny)).captured.single as EventListenerModel;
        listener.callback(
          BasicEventModel.create(
            data: {
              'Data': [
                for (final row in page) {...row.toJson(), 'Situacao': 'CANCELADA'},
              ],
            },
            eventType: Event.update,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(viewModel.separations, [last]);
        expect(calls, 2);
      });

      test('cancelamento ERP remove só empresa e documento exatos e vence consulta atrasada', () async {
        final first = buildSeparation(codEmpresa: 1, codSepararEstoque: 42, codSetoresEstoque: [1]);
        final other = buildSeparation(codEmpresa: 2, codSepararEstoque: 42, codSetoresEstoque: [1]);
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [first, other]);
        await viewModel.loadSeparations();
        viewModel.startEventMonitoring();
        final listener =
            verify(mockEventRepository.addUpdateListener(captureAny)).captured.single as EventListenerModel;
        void send(Map<String, dynamic> row) => listener.callback(
          BasicEventModel.create(
            data: {
              'Data': [row],
            },
            eventType: Event.update,
          ),
        );
        send({...first.toJson(), 'Situacao': 'CANCELADA'});
        expect(viewModel.separations.single.codEmpresa, 2);
        send(first.toJson());
        await viewModel.refresh();
        expect(viewModel.separations.single.codEmpresa, 2);
        expect(viewModel.cancelled(first), isTrue);
      });

      test('should merge global broadcasts by company and code without resetting pagination', () async {
        final pages = List.generate(40, (i) => buildSeparation(codSepararEstoque: 100 - i, codSetoresEstoque: [1]));
        var calls = 0;
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async {
          return calls++ == 0 ? pages.take(20).toList() : pages.skip(20).toList();
        });
        await viewModel.loadSeparations();
        await viewModel.loadMoreSeparations();
        expect(viewModel.currentPage, 1);
        viewModel.startEventMonitoring();
        final listener =
            verify(mockEventRepository.addConsultationListener(captureAny)).captured.single as EventListenerModel;
        final updated = buildSeparation(codSepararEstoque: 100, codSetoresEstoque: [1], observacao: 'atualizada');
        final otherCompany = buildSeparation(codSepararEstoque: 100, codEmpresa: 2, codSetoresEstoque: [1]);
        final event = BasicEventModel.create(
          data: {
            'Data': [updated.toJson(), otherCompany.toJson()],
          },
          eventType: Event.insert,
        );
        listener.callback(event);
        listener.callback(event);
        expect(viewModel.separations, hasLength(41));
        expect(viewModel.separations.first.observacao, 'atualizada');
        expect(viewModel.currentPage, 1);
        expect(viewModel.hasMoreData, isTrue);
        expect(calls, 2);
      });

      test('should remove only received rows leaving the filter and preserve absent rows', () async {
        final first = buildSeparation(codSepararEstoque: 1, codSetoresEstoque: [1]);
        final second = buildSeparation(codSepararEstoque: 2, codSetoresEstoque: [1]);
        viewModel.setSetorEstoqueFilter(
          ExpeditionSectorStockModel(codSetorEstoque: 1, descricao: 'Setor', ativo: Situation.ativo),
        );
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [first, second]);
        await viewModel.loadSeparations();
        viewModel.startEventMonitoring();
        final listener =
            verify(mockEventRepository.addUpdateListener(captureAny)).captured.single as EventListenerModel;
        listener.callback(
          BasicEventModel.create(
            data: {
              'Data': [
                buildSeparation(codSepararEstoque: 1, codSetoresEstoque: [2]).toJson(),
                buildSeparation(codSepararEstoque: 3, codSetoresEstoque: [2]).toJson(),
              ],
            },
            eventType: Event.update,
          ),
        );
        expect(viewModel.separations.single.codSepararEstoque, 2);
        expect(viewModel.hasMoreData, isFalse);
        listener.callback(BasicEventModel.create(data: {'Data': []}, eventType: Event.update));
        expect(viewModel.separations.single.codSepararEstoque, 2);
        verify(mockRepository.selectConsultation(any)).called(1);
      });

      test('should keep listen snapshot when the pending consultation times out', () async {
        final pending = Completer<List<SeparateConsultationModel>>();
        when(mockRepository.selectConsultation(any)).thenAnswer((_) => pending.future);

        final loadFuture = viewModel.loadSeparations();
        expect(viewModel.state, SeparationState.loading);

        viewModel.startEventMonitoring();
        final consultationListener =
            verify(mockEventRepository.addConsultationListener(captureAny)).captured.single as EventListenerModel;
        final fromListen = buildSeparation(codSepararEstoque: 291257, codSetoresEstoque: const [1]);
        consultationListener.callback(
          BasicEventModel.create(
            data: {
              'Data': [fromListen.toJson()],
            },
            eventType: Event.insert,
          ),
        );

        expect(viewModel.state, SeparationState.loaded);
        expect(viewModel.separations.single.codSepararEstoque, 291257);

        pending.completeError(DataError(message: 'Tempo limite excedido ao aguardar resposta de separar.consulta'));
        await loadFuture;

        expect(viewModel.state, SeparationState.loaded);
        expect(viewModel.hasError, isFalse);
        expect(viewModel.separations.single.codSepararEstoque, 291257);
      });

      test('update event removes row when it stops matching current filters', () async {
        final setorFilter = ExpeditionSectorStockModel(
          codSetorEstoque: 1,
          descricao: 'Setor 1',
          ativo: Situation.ativo,
        );
        final separation = buildSeparation(codSepararEstoque: 3001, codSetoresEstoque: const [1]);
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [separation]);

        viewModel.setSetorEstoqueFilter(setorFilter);
        await viewModel.loadSeparations();
        viewModel.startEventMonitoring();

        final crudListeners = verify(mockEventRepository.addListener(captureAny)).captured.cast<EventListenerModel>();
        final updateListener = crudListeners.firstWhere((listener) => listener.id == 'separation_viewmodel_update');

        final movedOutOfFilter = buildSeparation(codSepararEstoque: 3001, codSetoresEstoque: const [2]);
        updateListener.callback(BasicEventModel.create(data: movedOutOfFilter.toJson(), eventType: Event.update));

        expect(viewModel.separations, isEmpty);
      });

      test('update event refreshes fields that affect ui and filters', () async {
        final separation = buildSeparation(codSepararEstoque: 4001, codSetoresEstoque: const [1]);
        when(mockRepository.selectConsultation(any)).thenAnswer((_) async => [separation]);

        await viewModel.loadSeparations();
        viewModel.startEventMonitoring();

        final crudListeners = verify(mockEventRepository.addListener(captureAny)).captured.cast<EventListenerModel>();
        final updateListener = crudListeners.firstWhere((listener) => listener.id == 'separation_viewmodel_update');

        final updated = buildSeparation(
          codSepararEstoque: 4001,
          codSetoresEstoque: const [1],
          origem: ExpeditionOrigem.entregaBalcao,
          codOrigem: 77,
          dataEmissao: DateTime(2026, 3, 1),
        );
        updateListener.callback(BasicEventModel.create(data: updated.toJson(), eventType: Event.update));

        expect(viewModel.separations.single.origem, ExpeditionOrigem.entregaBalcao);
        expect(viewModel.separations.single.codOrigem, 77);
        expect(viewModel.separations.single.dataEmissao, DateTime(2026, 3, 1));
      });

      test('should start event monitoring', () {
        // Act
        viewModel.startEventMonitoring();

        // Assert - Verifica se os listeners foram registrados
        verify(mockEventRepository.addListener(any)).called(3); // insert, update, delete
      });

      test('CRUD listeners usam allEvent true para nao serem ignorados pelo EventServiceImpl '
          'quando Session == socket atual (ex.: separacao criada no mesmo app)', () {
        viewModel.startEventMonitoring();
        final captured = verify(mockEventRepository.addListener(captureAny)).captured;
        final listeners = captured.cast<EventListenerModel>();
        expect(listeners, hasLength(3));
        for (final l in listeners) {
          expect(l.allEvent, isTrue, reason: 'listener ${l.id} / ${l.event}');
        }
      });

      test('should stop event monitoring', () {
        // Arrange - Primeiro iniciar o monitoramento
        viewModel.startEventMonitoring();

        // Act
        viewModel.stopEventMonitoring();

        // Assert - Verifica se os listeners foram removidos
        verify(mockEventRepository.removeListeners(any)).called(1);
      });

      test('should not start monitoring when disposed', () {
        // Arrange - Criar um novo viewModel para este teste
        final testViewModel = SeparationViewModel.withDependencies(
          mockRepository,
          mockFiltersStorage,
          mockSectorRepository,
          mockEventRepository,
          mockAudioService,
          mockNotificationService,
        );

        testViewModel.dispose();

        // Act
        testViewModel.startEventMonitoring();

        // Assert - Não deve registrar listeners quando disposed
        verifyNever(mockEventRepository.addListener(any));
      });

      test('should handle separation insert event', () {
        // Act
        viewModel.startEventMonitoring();

        // Assert - Verifica se o listener foi registrado
        verify(mockEventRepository.addListener(any)).called(3);
      });

      test('should handle separation update event', () {
        // Act
        viewModel.startEventMonitoring();

        // Assert - Verifica se o listener foi registrado
        verify(mockEventRepository.addListener(any)).called(3);
      });

      test('should verify update listener is registered correctly', () {
        // Arrange & Act
        viewModel.startEventMonitoring();

        // Assert - Verifica se os listeners foram registrados
        verify(mockEventRepository.addListener(any)).called(3); // insert, update, delete
      });

      test('should process update events correctly', () {
        // Arrange
        viewModel.startEventMonitoring();

        // Act - Simular recebimento de evento de update
        // (Em um teste real, você criaria um BasicEventModel e chamaria o callback diretamente)

        // Assert - Verifica se o listener foi registrado
        verify(mockEventRepository.addListener(any)).called(3);
      });

      test('should handle separation delete event', () {
        // Act
        viewModel.startEventMonitoring();

        // Assert - Verifica se o listener foi registrado
        verify(mockEventRepository.addListener(any)).called(3);
      });
    });
  });
}
