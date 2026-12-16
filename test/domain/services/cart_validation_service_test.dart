import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';

import '../../mocks/user_system_model_mock.dart';

void main() {
  group('CartValidationService', () {
    late _FakeSeparateItemConsultationRepository repo;
    late CartValidationService service;

    SeparateItemConsultationModel item({double qSep = 0, double qTotal = 10, int? codSetor}) {
      return SeparateItemConsultationModel(
        codEmpresa: 1,
        codSepararEstoque: 100,
        item: 'I1',
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 100,
        codProduto: 1,
        nomeProduto: 'P',
        ativo: Situation.ativo,
        codTipoProduto: '1',
        codUnidadeMedida: 'UN',
        nomeUnidadeMedida: 'UN',
        codGrupoProduto: 1,
        nomeGrupoProduto: 'G',
        codSetorEstoque: codSetor,
        nomeSetorEstoque: 'S',
        codigoBarras: '1',
        codLocalArmazenagem: 1,
        nomeLocaArmazenagem: 'L',
        quantidade: qTotal,
        quantidadeInterna: qTotal,
        quantidadeExterna: 0,
        quantidadeSeparacao: qSep,
        unidadeMedidas: const [],
      );
    }

    ExpeditionCartRouteInternshipConsultationModel cart({required int codUsuarioInicio, String nome = 'Dono'}) {
      return ExpeditionCartRouteInternshipConsultationModel(
        codEmpresa: 1,
        codCarrinhoPercurso: 1,
        item: '000',
        codPercursoEstagio: 1,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 100,
        situacao: ExpeditionSituation.separando,
        carrinhoAgrupador: Situation.inativo,
        codCarrinho: 10,
        nomeCarrinho: 'C',
        codigoBarrasCarrinho: '1',
        ativo: Situation.ativo,
        codUsuarioInicio: codUsuarioInicio,
        nomeUsuarioInicio: nome,
        dataInicio: DateTime(2026, 1, 1),
        horaInicio: '08:00:00',
      );
    }

    setUp(() {
      repo = _FakeSeparateItemConsultationRepository();
      service = CartValidationService(repository: repo);
    });

    test('setor completo permite revisar SP ou QE somente do próprio estágio e setor', () async {
      final scans = _Scans();
      final validation = CartValidationService(repository: repo, scans: scans);
      final stage = cart(codUsuarioInicio: 1).copyWith(item: '00001');
      expect(validation.hasPendingItemsForUserSector(items: [item(qSep: 10, codSetor: 7)], userSectorCode: 7), isFalse);
      for (final status in ['SP', 'QE', 'FN', 'CA']) {
        scans.status = status;
        expect(await validation.hasEditableScans(stage, 7), const {'SP', 'QE'}.contains(status));
        expect(await validation.hasEditableScans(stage, 8), isFalse);
        expect(await validation.hasEditableScans(stage.copyWith(item: '00002'), 7), isFalse);
      }
    });
    test('permissoes outro usuario seguem flags', () {
      final u = createTestUserSystem();
      expect(service.canEditOtherUserCart(u), isFalse);
      expect(service.canSaveOtherUserCart(u), isFalse);
      expect(service.canDeleteOtherUserCart(u), isFalse);
    });

    test('canAccessCart mesmo usuario sem permissao extra', () {
      expect(service.canAccessCart(currentUserCode: 5, cartOwnerCode: 5, hasPermission: false), isTrue);
    });

    test('canAccessCart usuario diferente exige permissao', () {
      expect(service.canAccessCart(currentUserCode: 5, cartOwnerCode: 9, hasPermission: false), isFalse);
      expect(service.canAccessCart(currentUserCode: 5, cartOwnerCode: 9, hasPermission: true), isTrue);
    });

    test('validateCartAccess permite dono para edit', () {
      final r = service.validateCartAccess(
        currentUserCode: 1,
        cart: cart(codUsuarioInicio: 1),
        userModel: createTestUserSystem(),
        accessType: CartAccessType.edit,
      );
      expect(r.canAccess, isTrue);
    });

    test('validateCartAccess nega outro usuario sem permissao de edicao', () {
      final r = service.validateCartAccess(
        currentUserCode: 2,
        cart: cart(codUsuarioInicio: 1, nome: 'Dono'),
        userModel: createTestUserSystem(),
        accessType: CartAccessType.edit,
      );
      expect(r.canAccess, isFalse);
      expect(r.reason, CartAccessDeniedReason.differentUser);
      expect(r.cartOwnerName, equals('Dono'));
    });

    test('hasPendingItemsForUserSector usa a lista ja carregada', () {
      final pendingInSector = item(qSep: 0, qTotal: 5, codSetor: 7);
      final otherSector = item(qSep: 0, qTotal: 5, codSetor: 99);
      final completed = item(qSep: 5, qTotal: 5, codSetor: 7);

      expect(service.hasPendingItemsForUserSector(items: [pendingInSector], userSectorCode: 7), isTrue);
      expect(
        service.hasPendingItemsForUserSector(items: [item(qSep: 0, qTotal: 5, codSetor: null)], userSectorCode: 7),
        isTrue,
      );
      expect(service.hasPendingItemsForUserSector(items: [otherSector, completed], userSectorCode: 7), isFalse);
    });

    for (final (user, product) in [(0, 7), (7, 0)]) {
      test('should include pending products when operator $user or product $product has sector zero', () async {
        repo.items = [item(qSep: 0, qTotal: 5, codSetor: product)];
        expect(service.hasPendingItemsForUserSector(items: repo.items, userSectorCode: user), isTrue);
        expect(await service.hasItemsForUserSector(codEmpresa: 1, codOrigem: 100, userSectorCode: user), isTrue);
      });
    }

    test('hasItemsForUserSector retorna true quando ha pendencia no setor', () async {
      repo.items = [item(qSep: 0, qTotal: 5, codSetor: 7)];

      final ok = await service.hasItemsForUserSector(codEmpresa: 1, codOrigem: 100, userSectorCode: 7);

      expect(ok, isTrue);
    });

    test('hasItemsForUserSector retorna true quando ha pendencia sem setor', () async {
      repo.items = [item(qSep: 0, qTotal: 5, codSetor: null)];

      final ok = await service.hasItemsForUserSector(codEmpresa: 1, codOrigem: 100, userSectorCode: 7);

      expect(ok, isTrue);
    });

    test('hasItemsForUserSector retorna false quando setor nao tem pendencia', () async {
      repo.items = [item(qSep: 0, qTotal: 5, codSetor: 99)];

      final ok = await service.hasItemsForUserSector(codEmpresa: 1, codOrigem: 100, userSectorCode: 7);

      expect(ok, isFalse);
    });

    test('hasItemsForUserSector fallback true quando repositorio falha', () async {
      repo.throwOnSelect = true;

      final ok = await service.hasItemsForUserSector(codEmpresa: 1, codOrigem: 100, userSectorCode: 7);

      expect(ok, isTrue);
    });
  });
}

class _FakeSeparateItemConsultationRepository implements BasicConsultationRepository<SeparateItemConsultationModel> {
  List<SeparateItemConsultationModel> items = [];
  bool throwOnSelect = false;

  @override
  Future<List<SeparateItemConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async {
    if (throwOnSelect) {
      throw Exception('rede');
    }
    var filtered = items.where((item) {
      for (final param in queryBuilder.params) {
        if (param.key == 'CodSetorEstoque' &&
            param.operator == 'IN' &&
            !(param.value as List).contains(item.codSetorEstoque)) {
          return false;
        }
        if (param.key == 'CodSetorEstoque' && param.operator == 'IS NULL' && item.codSetorEstoque != null) {
          return false;
        }
      }
      return true;
    }).toList();
    final pagination = queryBuilder.pagination;
    if (pagination != null) {
      final start = pagination.offset;
      if (start >= filtered.length) {
        return <SeparateItemConsultationModel>[];
      }
      final end = (start + pagination.limit).clamp(0, filtered.length);
      filtered = filtered.sublist(start, end);
    }
    return filtered;
  }
}

class _Scans implements BasicConsultationRepository<SeparationItemConsultationModel> {
  String status = 'SP';
  @override
  Future<List<SeparationItemConsultationModel>> selectConsultation(QueryBuilder q) async {
    expect(q.shouldFetchAllPages, isTrue);
    return [
      SeparationItemConsultationModel.fromJson({
        'CodEmpresa': 1,
        'CodSepararEstoque': 100,
        'CodCarrinho': 10,
        'CodCarrinhoPercurso': 1,
        'ItemCarrinhoPercurso': '00001',
        'CodSetorEstoque': 7,
        'Item': '00003',
        'Situacao': status,
        'DataSeparacao': '2026-12-16',
        'Quantidade': '2.0000',
      }),
    ];
  }
}
