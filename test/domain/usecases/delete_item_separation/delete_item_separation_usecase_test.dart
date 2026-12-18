import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/data/repositories/separation_item_repository_impl.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/entity_type_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_usecase.dart';

import '../../../support/fake_user_session_service.dart';
import '../../../support/in_memory_separate_model_repository.dart';
import '../../../support/in_memory_separation_item_repositories.dart';

void main() {
  final validParams = DeleteItemSeparationParams(SeparationItemConsultationModel.fromJson(_separationRow().toJson()));

  group('DeleteItemSeparationUseCase', () {
    for (final change in <String, dynamic>{
      'CodProduto': 2,
      'CodCarrinhoPercurso': 999,
      'ItemCarrinhoPercurso': '00002',
      'SessionId': 'outra',
      'CodSeparador': 7,
      'Quantidade': '2.0001',
      'CodUnidadeMedida': 'CX',
      'HoraSeparacao': '15:00:00',
    }.entries) {
      test('should preserve replacement SP when ${change.key} changes during confirmation', () async {
        final scans = InMemorySeparationItemRepository([
          SeparationItemModel.fromJson({..._separationRow().toJson(), change.key: change.value}),
        ]);
        final useCase = DeleteItemSeparationUseCase(
          separateItemRepository: InMemorySeparateItemRepository([_separateItemRow()]),
          separationItemRepository: scans,
          separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
          userSessionService: FakeUserSessionService(),
        );
        expect(
          (await useCase(validParams)).exceptionOrNull(),
          isA<DataFailure>().having((f) => f.code, 'code', '50092'),
        );
        expect(scans.rows, hasLength(1));
      });
    }
    test('recusa gravações genéricas FN e CA antes de acessar o socket', () async {
      final repository = SeparationItemRepositoryImpl();
      for (final status in [ExpeditionItemSituation.finalizado, ExpeditionItemSituation.cancelado]) {
        final scan = _separationRow().copyWith(situacao: status);
        expect(() => repository.insert(scan), throwsA(isA<DataError>()));
        expect(() => repository.delete(scan), throwsA(isA<DataError>()));
        await expectLater(repository.update(scan), throwsA(isA<DataError>()));
      }
    });
    test('recusa QE na lixeira física sem contexto versionado', () async {
      final row = _separationRow().copyWith(situacao: ExpeditionItemSituation.quebraEstoque);
      final marks = InMemorySeparationItemRepository([row]);
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: _EmptySeparateItemRepository(),
        separationItemRepository: marks,
        separateRepository: _EmptySeparateRepository(),
        userSessionService: FakeUserSessionService(),
      );
      final result = await useCase(validParams);
      expect(result.isError(), isTrue);
      expect(await marks.select(QueryBuilder()), [row]);
    });

    test('DataError na busca do item vira DataFailure', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: _EmptySeparateItemRepository(),
        separationItemRepository: _ThrowingSeparationItemRepository(),
        separateRepository: _EmptySeparateRepository(),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<DataFailure>());
    });

    test('retorna ValidationFailure quando parametros invalidos', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: InMemorySeparationItemRepository([]),
        separateRepository: InMemorySeparateModelRepository([]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(DeleteItemSeparationParams(validParams.expected.copyWith(codEmpresa: 0)));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<ValidationFailure>());
    });

    test('retorna AuthFailure quando sessao sem usuario', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: InMemorySeparationItemRepository([]),
        separateRepository: InMemorySeparateModelRepository([]),
        userSessionService: FakeUserSessionService(loggedOut: true),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<AuthFailure>());
    });

    test('retorna DataFailure quando separation_item nao existe', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: InMemorySeparationItemRepository([]),
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as DataFailure;
      expect(failure.code, 'NOT_FOUND');
    });

    test('retorna DataFailure quando separate_item nao existe', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: InMemorySeparationItemRepository([_separationRow()]),
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as DataFailure;
      expect(failure.code, 'NOT_FOUND');
    });

    test('retorna DataFailure quando cabecalho separate nao existe', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([_separateItemRow()]),
        separationItemRepository: InMemorySeparationItemRepository([_separationRow()]),
        separateRepository: InMemorySeparateModelRepository([]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as DataFailure;
      expect(failure.code, 'NOT_FOUND');
    });

    test('retorna BusinessFailure quando separacao nao esta SEPARANDO', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([_separateItemRow()]),
        separationItemRepository: InMemorySeparationItemRepository([_separationRow()]),
        separateRepository: InMemorySeparateModelRepository([
          _headerSeparando().copyWith(situacao: ExpeditionSituation.separado),
        ]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<BusinessFailure>());
    });

    test('relê a linha com o mesmo Item quando o produto se repete', () async {
      final matching = _separateItemRow();
      final otherLine = _separateItemRow().copyWith(item: '00002', quantidadeSeparacao: 8);
      final separateItemRepo = ServerBalanceRepository([otherLine, matching], 4);
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: separateItemRepo,
        separationItemRepository: InMemorySeparationItemRepository([_separationRow()]),
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isSuccess(), isTrue);
      expect(result.getOrNull()!.updatedSeparateItem!.quantidadeSeparacao, 4.0);
      expect(separateItemRepo.rows.firstWhere((row) => row.item == '00002').quantidadeSeparacao, 8.0);
    });

    test('troca de sessão sob a trava impede exclusão da leitura já validada', () async {
      var generation = 1;
      final scans = InMemorySeparationItemRepository([_separationRow()]);
      final useCase = DeleteItemSeparationUseCase(
        generation: () => generation,
        guardItems: <T>(company, document, edit) async {
          generation++;
          return edit();
        },
        separateItemRepository: ServerBalanceRepository([_separateItemRow()], 8),
        separationItemRepository: scans,
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );
      final result = await useCase(validParams);
      expect(result.exceptionOrNull(), isA<AuthFailure>());
      expect(scans.rows, hasLength(1));
    });

    test('pendência de carrinho impede exclusão', () async {
      final separationRepo = InMemorySeparationItemRepository([_separationRow()]);
      final separateItemRepo = ServerBalanceRepository([_separateItemRow()], 8);
      final useCase = DeleteItemSeparationUseCase(
        guardItems: <T>(company, document, edit) async => throw DataFailure(code: 'CART_PENDING', message: 'Pendente'),
        separateItemRepository: separateItemRepo,
        separationItemRepository: separationRepo,
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.exceptionOrNull(), isA<DataFailure>().having((e) => e.code, 'code', 'CART_PENDING'));
      expect(separationRepo.rows, hasLength(1));
    });
    test('exclui uma vez e usa o saldo concorrente do servidor', () async {
      final separationRepo = InMemorySeparationItemRepository([_separationRow()]);
      final separateItemRepo = ServerBalanceRepository([_separateItemRow()], 8);
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: separateItemRepo,
        separationItemRepository: separationRepo,
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isSuccess(), isTrue);
      expect(separationRepo.rows, isEmpty);
      expect(separateItemRepo.reads, 2);
      expect(separateItemRepo.writes, 0);
      expect(result.getOrNull()!.updatedSeparateItem!.quantidadeSeparacao, 8);
      result.fold((success) {
        expect(success.deletedQuantity, 2.0);
        expect(success.hasUpdatedSeparateItem, isTrue);
      }, (_) => fail('expected success'));
    });

    test('retorna DataFailure com DELETE_FAILED quando delete nao remove na API', () async {
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([_separateItemRow()]),
        separationItemRepository: _SeparationDeleteReturnsEmpty([_separationRow()]),
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as DataFailure;
      expect(failure.code, 'DELETE_FAILED');
    });

    test('timeout após exclusão relê o saldo sem repetir ou compensar', () async {
      final scans = _LostDelete([_separationRow()]);
      final lines = ServerBalanceRepository([_separateItemRow()], 4);
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: lines,
        separationItemRepository: scans,
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );
      expect((await useCase(validParams)).isError(), isTrue);
      expect(scans.deletes, 1);
      expect(scans.rows, isEmpty);
      expect(lines.reads, 2);
      expect(lines.writes, 0);
    });

    test('não reinsere leitura quando a releitura do saldo falha', () async {
      final original = _separationRow();
      final separationRepo = InMemorySeparationItemRepository([original]);
      final separateItemRepo = ServerBalanceRepository([_separateItemRow()], null);
      final useCase = DeleteItemSeparationUseCase(
        separateItemRepository: separateItemRepo,
        separationItemRepository: separationRepo,
        separateRepository: InMemorySeparateModelRepository([_headerSeparando()]),
        userSessionService: FakeUserSessionService(),
      );

      final result = await useCase.call(validParams);

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as DataFailure;
      expect(failure.code, 'BALANCE_READ_FAILED');
      expect(separationRepo.rows, isEmpty);
      expect(separateItemRepo.rows.single.quantidadeSeparacao, 6.0);
    });
  });
}

SeparationItemModel _separationRow() {
  return SeparationItemModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    item: '00001',
    sessionId: 'abcd12345678',
    situacao: ExpeditionItemSituation.separado,
    codCarrinhoPercurso: 200,
    itemCarrinhoPercurso: '0001',
    codSeparador: 1,
    nomeSeparador: 'Op',
    dataSeparacao: DateTime(2026, 1, 1),
    horaSeparacao: '10:00:00',
    codProduto: 42,
    codUnidadeMedida: 'UN',
    quantidade: 2.0,
  );
}

SeparateItemModel _separateItemRow() {
  return SeparateItemModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    item: '00001',
    codSetorEstoque: 1,
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 100,
    codLocalArmazenagem: 1,
    codProduto: 42,
    codUnidadeMedida: 'UN',
    quantidade: 10,
    quantidadeInterna: 10,
    quantidadeExterna: 0,
    quantidadeSeparacao: 6,
  );
}

SeparateModel _headerSeparando() {
  return SeparateModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 100,
    codTipoOperacaoExpedicao: 1,
    tipoEntidade: EntityType.cliente,
    codEntidade: 1,
    nomeEntidade: 'Cliente',
    situacao: ExpeditionSituation.separando,
    data: DateTime(2026, 1, 1),
    hora: '08:00:00',
    codPrioridade: 1,
  );
}

class _SeparationDeleteReturnsEmpty implements BasicRepository<SeparationItemModel> {
  _SeparationDeleteReturnsEmpty(this._rows);

  final List<SeparationItemModel> _rows;

  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) async => <SeparationItemModel>[];

  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) async => <SeparationItemModel>[];

  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) async => List<SeparationItemModel>.from(_rows);

  @override
  Future<List<SeparationItemModel>> update(SeparationItemModel entity) async => <SeparationItemModel>[];
}

class _ThrowingSeparationItemRepository implements BasicRepository<SeparationItemModel> {
  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) async => [entity];

  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) async => [entity];

  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) async {
    throw DataError(message: 'erro api');
  }

  @override
  Future<List<SeparationItemModel>> update(SeparationItemModel entity) async => [entity];
}

class _EmptySeparateItemRepository implements BasicRepository<SeparateItemModel> {
  @override
  Future<List<SeparateItemModel>> delete(SeparateItemModel entity) async => [entity];

  @override
  Future<List<SeparateItemModel>> insert(SeparateItemModel entity) async => [entity];

  @override
  Future<List<SeparateItemModel>> select(QueryBuilder queryBuilder) async => [];

  @override
  Future<List<SeparateItemModel>> update(SeparateItemModel entity) async => [entity];
}

class _EmptySeparateRepository implements BasicRepository<SeparateModel> {
  @override
  Future<List<SeparateModel>> delete(SeparateModel entity) async => [entity];

  @override
  Future<List<SeparateModel>> insert(SeparateModel entity) async => [entity];

  @override
  Future<List<SeparateModel>> select(QueryBuilder queryBuilder) async => [];

  @override
  Future<List<SeparateModel>> update(SeparateModel entity) async => [entity];
}

class _LostDelete extends InMemorySeparationItemRepository {
  _LostDelete(super.rows);
  int deletes = 0;
  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) async {
    deletes++;
    await super.delete(entity);
    throw TimeoutException('delete');
  }
}
