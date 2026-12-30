import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'dart:async';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_failure.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/add_item_separation/add_item_separation_usecase.dart';

import '../../mocks/user_system_model_mock.dart';
import '../../support/fake_user_session_service.dart';
import '../../support/in_memory_separation_item_repositories.dart';

void main() {
  AddItemSeparationParams baseParams({double quantidade = 2.0, StockShortageQuantity? exact}) {
    return AddItemSeparationParams(
      codEmpresa: 1,
      codSepararEstoque: 100,
      sessionId: 'abcd12345678',
      codCarrinhoPercurso: 200,
      itemCarrinhoPercurso: '00001',
      itemSepararEstoque: '00001',
      codSeparador: 1,
      nomeSeparador: 'Operador',
      codProduto: 42,
      codUnidadeMedida: 'UN',
      quantidade: exact == null ? quantidade : null,
      exact: exact,
    );
  }

  UserSystemModel user() => createDefaultTestUserSystem();

  SeparateItemModel separateAvailable({double qSep = 5.0}) {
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
      quantidadeSeparacao: qSep,
    );
  }

  group('AddItemSeparationUseCase', () {
    test('retorna invalidParams quando parametros invalidos', () async {
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: _TrackingSeparationRepo(),
        userSessionService: FakeUserSessionService(),
      );

      final bad = AddItemSeparationParams(
        codEmpresa: 0,
        codSepararEstoque: 100,
        sessionId: 'abcd12345678',
        codCarrinhoPercurso: 200,
        itemCarrinhoPercurso: '00001',
        itemSepararEstoque: '00001',
        codSeparador: 1,
        nomeSeparador: 'Op',
        codProduto: 42,
        codUnidadeMedida: 'UN',
        quantidade: 1,
      );

      final result = await uc.call(bad, userSystem: user());

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
      expect(failure?.type, AddItemSeparationFailureType.invalidParams);
    });

    test('retorna separateItemNotFound quando produto nao existe', () async {
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([]),
        separationItemRepository: _TrackingSeparationRepo(),
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams(), userSystem: user());

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
      expect(failure?.type, AddItemSeparationFailureType.separateItemNotFound);
    });

    test('retorna insufficientQuantity quando estoque disponivel menor que solicitado', () async {
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([separateAvailable(qSep: 9.0)]),
        separationItemRepository: _TrackingSeparationRepo(),
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams(quantidade: 2.0), userSystem: user());

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
      expect(failure?.type, AddItemSeparationFailureType.insufficientQuantity);
    });

    test('retorna insertSeparationItemFailed quando insert nao persiste', () async {
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([separateAvailable()]),
        separationItemRepository: _InsertFailsSeparationRepo(),
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams(), userSystem: user());

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
      expect(failure?.type, AddItemSeparationFailureType.insertSeparationItemFailed);
    });

    test('preserva a leitura se o saldo não puder ser relido', () async {
      final separationRepo = _TrackingSeparationRepo();
      final uc = AddItemSeparationUseCase(
        separateItemRepository: ServerBalanceRepository([separateAvailable()], null),
        separationItemRepository: separationRepo,
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams(), userSystem: user());

      expect(result.isError(), isTrue);
      final failure = result.exceptionOrNull() as AddItemSeparationFailure?;
      expect(failure?.type, AddItemSeparationFailureType.balanceReadFailed);
      expect(failure?.code, 'SCAN_UNCONFIRMED');
      expect(separationRepo.deleteCallCount, 0);
      expect(separationRepo._rows, hasLength(1));
    });

    test('F9 na linha impede SP até liberação sem enfileirar a escrita', () async {
      final repo = _TrackingSeparationRepo();
      final uc = AddItemSeparationUseCase(
        separateItemRepository: ServerBalanceRepository([separateAvailable()], 9),
        separationItemRepository: repo,
        userSessionService: FakeUserSessionService(),
      );
      final p = baseParams();
      final release = uc.lineEdits.acquire(p.codEmpresa, p.codSepararEstoque, p.itemSepararEstoque, shortage: true);
      expect(
        (await uc(p, userSystem: user())).exceptionOrNull(),
        isA<StockShortageFailure>().having((e) => e.code, 'code', 'LINE_BUSY'),
      );
      expect(repo._rows, isEmpty);
      release();
      expect((await uc(p, userSystem: user())).isSuccess(), isTrue);
      expect(repo._rows, hasLength(1));
    });
    test('usa o saldo concorrente relido após a bipagem', () async {
      final separationRepo = _TrackingSeparationRepo();
      final uc = AddItemSeparationUseCase(
        separateItemRepository: ServerBalanceRepository([separateAvailable()], 9),
        separationItemRepository: separationRepo,
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams(), userSystem: user());

      expect(result.isSuccess(), isTrue);
      result.fold((success) {
        expect(success.createdSeparationItem.situacao, ExpeditionItemSituation.separado);
        expect(success.updatedSeparateItem.quantidadeSeparacao, 9.0);
        expect(success.addedQuantity, 2.0);
      }, (_) => fail('expected success'));
    });

    test('usa o itemSepararEstoque para reler a linha correta quando o produto se repete', () async {
      final separationRepo = _TrackingSeparationRepo();
      final separateItemRepository = ServerBalanceRepository(
        [separateAvailable(qSep: 1.0), separateAvailable(qSep: 4.0).copyWith(item: '00002')],
        6,
        item: '00002',
      );
      final uc = AddItemSeparationUseCase(
        separateItemRepository: separateItemRepository,
        separationItemRepository: separationRepo,
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(
        baseParams(quantidade: 2.0).copyWithForTest(itemSepararEstoque: '00002'),
        userSystem: user(),
      );

      expect(result.isSuccess(), isTrue);
      final success = result.getOrNull()!;
      expect(success.updatedSeparateItem.item, equals('00002'));
      expect(success.updatedSeparateItem.quantidadeSeparacao, equals(6.0));
      expect(separateItemRepository.rows.firstWhere((row) => row.item == '00001').quantidadeSeparacao, equals(1.0));
    });

    for (final conflict in [true, false]) {
      test('should not repeat or undo an insert when conflict=$conflict', () async {
        final scans = _LostInsert(conflict);
        final line = ServerBalanceRepository([separateAvailable()], 7);
        final useCase = AddItemSeparationUseCase(
          separateItemRepository: line,
          separationItemRepository: scans,
          userSessionService: FakeUserSessionService(),
        );
        final result = await useCase(baseParams(), userSystem: user());
        expect((result.exceptionOrNull() as AddItemSeparationFailure).code, conflict ? '50092' : 'SCAN_UNCONFIRMED');
        expect((result.exceptionOrNull() as AddItemSeparationFailure).userMessage, contains('Reabra'));
        expect(scans.writes, 1);
        expect(scans.deleteCallCount, 0);
        expect(line.reads, 2);
        expect(line.writes, 0);
      });
    }
    for (final changedSession in [false, true]) {
      test('bloqueia bipagem com operador divergente ou troca durante edição (troca=$changedSession)', () async {
        final scans = _TrackingSeparationRepo();
        var generation = 1;
        final session = FakeUserSessionService.defaultLoggedInAppUser();
        final other = UserSystemModel.fromJson({...user().toMap(), 'CodUsuario': 42});
        final useCase = AddItemSeparationUseCase(
          generation: () => generation,
          guardItems: <T>(company, document, edit) async {
            if (changedSession) generation++;
            return edit();
          },
          separateItemRepository: ServerBalanceRepository([separateAvailable()], 8),
          separationItemRepository: scans,
          userSessionService: FakeUserSessionService(
            session: changedSession ? session : session.copyWith(userSystemModel: other),
          ),
        );
        final result = await useCase(baseParams(), userSystem: user());
        expect(result.exceptionOrNull(), isA<AuthFailure>());
        expect(scans._rows, isEmpty);
      });
    }

    test('preserva 14+4 no lançamento, recibo e resumo sem usar o double aproximado', () async {
      final line = SeparateItemModel.fromJson({
        ...separateAvailable().toJson(),
        'Quantidade': '99999999999999.9999',
        'QuantidadeSeparacao': '0.0000',
      });
      final scans = _TrackingSeparationRepo();
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([line]),
        separationItemRepository: scans,
        userSessionService: FakeUserSessionService(),
      );
      final result = await uc(baseParams(exact: StockShortageQuantity.maximum), userSystem: user());
      expect(scans._rows.single.toJson()['Quantidade'], '99999999999999.9999');
      expect(result.getOrThrow().operationSummary, contains('99999999999999.9999'));
    });

    test('saldo de 0,9999 não permite bipar uma unidade no limite de 14 dígitos', () async {
      final line = SeparateItemModel.fromJson({
        ...separateAvailable().toJson(),
        'Quantidade': '99999999999999.0001',
        'QuantidadeSeparacao': '99999999999998.0002',
      }).copyWith();
      expect(line.available.wireValue, '0.9999');
      expect(line.toJson()['QuantidadeSeparacao'], '99999999999998.0002');
      final scans = _TrackingSeparationRepo();
      final useCase = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([line]),
        separationItemRepository: scans,
        userSessionService: FakeUserSessionService(),
      );
      final result = await useCase(baseParams(quantidade: 1), userSystem: user());
      expect(
        (result.exceptionOrNull() as AddItemSeparationFailure).type,
        AddItemSeparationFailureType.insufficientQuantity,
      );
      expect(scans._rows, isEmpty);
    });

    test('pendência de carrinho impede bipagem', () async {
      final scans = _TrackingSeparationRepo();
      final line = ServerBalanceRepository([separateAvailable()], 8);
      final useCase = AddItemSeparationUseCase(
        guardItems: <T>(company, document, edit) async => throw DataFailure(code: 'CART_PENDING', message: 'Pendente'),
        separateItemRepository: line,
        separationItemRepository: scans,
        userSessionService: FakeUserSessionService(),
      );
      final result = await useCase(baseParams(), userSystem: user());
      expect(result.exceptionOrNull(), isA<DataFailure>().having((e) => e.code, 'code', 'CART_PENDING'));
      expect(scans._rows, isEmpty);
    });
    test('relê o saldo sem update, compensação ou reenvio', () async {
      final scans = _TrackingSeparationRepo();
      final line = ServerBalanceRepository([separateAvailable()], 8);
      final useCase = AddItemSeparationUseCase(
        separateItemRepository: line,
        separationItemRepository: scans,
        userSessionService: FakeUserSessionService(),
      );
      final result = await useCase(baseParams(), userSystem: user());
      expect(result.isSuccess(), isTrue);
      expect(line.writes, 0);
      expect(line.reads, 2);
      expect(result.getOrNull()!.newTotalSeparationQuantity, 8);
      expect(scans._rows, hasLength(1));
      expect(scans.deleteCallCount, 0);
    });
    test('should reject invalid quantities before sending', () {
      for (final value in [double.nan, double.infinity, 0.00001]) {
        expect(baseParams(quantidade: value).isValid, isFalse);
      }
    });
    test('sem userSystem carrega sessao via IUserSessionService', () async {
      final separationRepo = _TrackingSeparationRepo();
      final uc = AddItemSeparationUseCase(
        separateItemRepository: InMemorySeparateItemRepository([separateAvailable()]),
        separationItemRepository: separationRepo,
        userSessionService: FakeUserSessionService(),
      );

      final result = await uc.call(baseParams());

      expect(result.isSuccess(), isTrue);
    });
  });
}

extension on AddItemSeparationParams {
  AddItemSeparationParams copyWithForTest({String? itemSepararEstoque}) {
    return AddItemSeparationParams(
      codEmpresa: codEmpresa,
      codSepararEstoque: codSepararEstoque,
      sessionId: sessionId,
      codCarrinhoPercurso: codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso,
      itemSepararEstoque: itemSepararEstoque ?? this.itemSepararEstoque,
      codSeparador: codSeparador,
      nomeSeparador: nomeSeparador,
      codProduto: codProduto,
      codUnidadeMedida: codUnidadeMedida,
      quantidade: quantidade,
    );
  }
}

class _TrackingSeparationRepo implements BasicRepository<SeparationItemModel> {
  final List<SeparationItemModel> _rows = [];
  int deleteCallCount = 0;

  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) async {
    deleteCallCount++;
    _rows.removeWhere(
      (r) =>
          r.codEmpresa == entity.codEmpresa &&
          r.codSepararEstoque == entity.codSepararEstoque &&
          r.item == entity.item &&
          r.codProduto == entity.codProduto,
    );
    return <SeparationItemModel>[entity];
  }

  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) async {
    final saved = entity.copyWith(item: '00009');
    _rows.add(saved);
    return [saved];
  }

  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) async => List<SeparationItemModel>.from(_rows);

  @override
  Future<List<SeparationItemModel>> update(SeparationItemModel entity) async {
    final i = _rows.indexWhere(
      (r) =>
          r.codEmpresa == entity.codEmpresa && r.codSepararEstoque == entity.codSepararEstoque && r.item == entity.item,
    );
    if (i < 0) {
      return <SeparationItemModel>[];
    }
    _rows[i] = entity;
    return <SeparationItemModel>[entity];
  }
}

class _InsertFailsSeparationRepo implements BasicRepository<SeparationItemModel> {
  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) async => <SeparationItemModel>[];

  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) async => <SeparationItemModel>[];

  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) async => <SeparationItemModel>[];

  @override
  Future<List<SeparationItemModel>> update(SeparationItemModel entity) async => <SeparationItemModel>[];
}

class _LostInsert extends _TrackingSeparationRepo {
  final bool conflict;
  int writes = 0;
  _LostInsert(this.conflict);
  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) async {
    writes++;
    if (conflict) throw DataError(message: 'Estágio encerrado', code: '50092');
    await super.insert(entity);
    throw TimeoutException('insert');
  }
}
