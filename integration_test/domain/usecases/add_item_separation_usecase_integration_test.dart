import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_failure.dart';
import 'package:data7_expedicao/data/repositories/separation_item_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/separate_item_repository_impl.dart';
import 'package:data7_expedicao/data/services/user_session_service.dart';

import '../../../test/mocks/separate_item_model_mock.dart';
import '../../../test/mocks/user_session_service_mock.dart';
import '../../../test/mocks/add_item_separation_params_mock.dart';
import '../../../test/core/usecase_integration_test_base.dart';
import '../../../test/core/socket_integration_test_base.dart';

void main() {
  group('AddItemSeparationUseCase Integration Tests', () {
    late AddItemSeparationUseCase useCase;
    late SeparateItemRepositoryImpl separateItemRepository;
    late SeparationItemRepositoryImpl separationItemRepository;
    late UserSessionService userSessionService;
    late String sessionId;

    setUpAll(SocketIntegrationTestBase.setupSocket);

    setUp(() async {
      await UseCaseIntegrationTestBase.ensureSocketConnection();

      sessionId = SocketConfig.sessionId!;
      separateItemRepository = SeparateItemRepositoryImpl();
      separationItemRepository = SeparationItemRepositoryImpl();
      userSessionService = MockUserSessionService();

      // Criar use case
      useCase = AddItemSeparationUseCase(
        separateItemRepository: separateItemRepository,
        separationItemRepository: separationItemRepository,
        userSessionService: userSessionService,
      );

      await readTestLine(separateItemRepository);
    });

    tearDownAll(SocketIntegrationTestBase.tearDownSocket);

    group('Teste de Sucesso', () {
      test('deve adicionar item à separação com sucesso', () async {
        UseCaseIntegrationTestBase.logTestStart('Adição de item à separação');
        UseCaseIntegrationTestBase.validateSocketState();

        // Arrange
        final params = createTestAddItemSeparationParamsWithSessionId(sessionId);
        final quantidadeSeparacaoAntes = (await readTestLine(separateItemRepository)).quantidadeSeparacao;

        // Act
        final result = await useCase.call(params);

        // Assert
        final success = result.getOrElse((error) {
          fail('❌ Teste falhou inesperadamente: ${error.toString()}');
        });

        addTearDown(() async {
          await separationItemRepository.delete(success.createdSeparationItem);
          expect((await readTestLine(separateItemRepository)).quantidadeSeparacao, quantidadeSeparacaoAntes);
        });
        expect(success.newTotalSeparationQuantity, (await readTestLine(separateItemRepository)).quantidadeSeparacao);

        expect(success.codProduto, equals(params.codProduto), reason: 'Código do produto deve coincidir');
        expect(success.addedQuantity, equals(params.quantidade), reason: 'Quantidade adicionada deve coincidir');
        expect(success.createdSeparationItem.sessionId, equals(params.sessionId), reason: 'SessionId deve coincidir');
        expect(
          success.createdSeparationItem.situacaoCode,
          equals(ExpeditionItemSituation.separado.code),
          reason: 'Item deve estar separado',
        );
        expect(
          success.newTotalSeparationQuantity,
          equals(quantidadeSeparacaoAntes + params.quantidade),
          reason:
              'Quantidade total separada deve ser a já acumulada ($quantidadeSeparacaoAntes) '
              'mais a desta operação (${params.quantidade})',
        );
        expect(success.separatorName, equals(params.nomeSeparador), reason: 'Nome do separador deve coincidir');
        expect(success.hasRemainingQuantity, isTrue, reason: 'Deve haver quantidade restante');

        UseCaseIntegrationTestBase.logTestSuccess('Adição de item', details: success.operationSummary);
      }, timeout: const Timeout(Duration(minutes: 2)));
    });

    group('Testes de Regras de Negócio', () {
      test('deve falhar quando quantidade solicitada excede disponível', () async {
        UseCaseIntegrationTestBase.logTestStart('Validação de quantidade excessiva');

        // Arrange
        final params = createTestAddItemSeparationParamsWithExcessiveQuantity(sessionId);

        // Act
        final result = await useCase.call(params);

        // Assert
        expect(result.isSuccess(), isFalse, reason: 'UseCase deveria falhar com quantidade excessiva');

        final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
        expect(failure, isNotNull, reason: 'Deveria ter uma falha');
        expect(failure!.type, equals(AddItemSeparationFailureType.insufficientQuantity));
        expect(failure.isBusinessError, isTrue);

        UseCaseIntegrationTestBase.logExpectedFailure('Quantidade excessiva', failure.type.toString(), failure.message);
      }, timeout: const Timeout(Duration(minutes: 1)));
    });

    group('Testes de Múltiplas Separações', () {
      test('deve adicionar múltiplos itens e atualizar quantidade corretamente', () async {
        UseCaseIntegrationTestBase.logTestStart('Múltiplas separações');

        final initialQuantitySeparated = (await readTestLine(separateItemRepository)).quantidadeSeparacao;

        // Criar parâmetros para duas separações
        final params1 = createTestAddItemSeparationParamsForMultiple1(sessionId);
        final params2 = createTestAddItemSeparationParamsForMultiple2(sessionId);

        // Executar separações
        final result1 = await useCase.call(params1);
        final success1 = result1.getOrElse((error) => fail(error.toString()));
        addTearDown(() async {
          await separationItemRepository.delete(success1.createdSeparationItem);
          expect((await readTestLine(separateItemRepository)).quantidadeSeparacao, initialQuantitySeparated);
        });
        final result2 = await useCase.call(params2);
        final success2 = result2.getOrElse((error) => fail(error.toString()));
        addTearDown(() async {
          await separationItemRepository.delete(success2.createdSeparationItem);
          expect((await readTestLine(separateItemRepository)).quantidadeSeparacao, success1.newTotalSeparationQuantity);
        });
        expect(success2.newTotalSeparationQuantity, (await readTestLine(separateItemRepository)).quantidadeSeparacao);

        // Verificar quantidade total
        final expectedTotal = initialQuantitySeparated + success1.addedQuantity + success2.addedQuantity;
        expect(
          success2.newTotalSeparationQuantity,
          closeTo(expectedTotal, 0.00001),
          reason:
              'Quantidade total deve ser: inicial ($initialQuantitySeparated) + '
              'primeira (${success1.addedQuantity}) + segunda (${success2.addedQuantity}) = $expectedTotal',
        );

        // Verificar incrementos individuais
        expect(
          success1.newTotalSeparationQuantity,
          closeTo(initialQuantitySeparated + success1.addedQuantity, 0.00001),
          reason: 'Primeira separação deve incrementar corretamente',
        );

        UseCaseIntegrationTestBase.logTestSuccess(
          'Múltiplas separações',
          details: 'Total acumulado: ${success2.newTotalSeparationQuantity}',
        );
      }, timeout: const Timeout(Duration(minutes: 2)));
    });
  });
}
