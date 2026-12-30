import 'package:data7_expedicao/domain/models/cart_reconciliation_failure.dart';
import 'dart:convert';
import 'package:data7_expedicao/data/repositories/cart_save_repository.dart';
import 'dart:async';
import 'package:data7_expedicao/domain/repositories/i_cart_save_repository.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_unidade_medida_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/tipo_fator_conversao_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_failure.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart';

import '../../support/fake_user_session_service.dart';
import '../../support/socket_response.dart';

class _Save implements ICartSaveRepository {
  int calls = 0;
  List<SeparationItemConsultationModel> sent = [];
  void Function(int)? onSave;
  @override
  Future<void> save(
    ExpeditionCartRouteInternshipModel stage,
    int operatorId,
    List<SeparationItemConsultationModel> items, {
    String? version,
  }) async {
    calls++;
    sent = items;
    onSave?.call(operatorId);
  }
}

class _Socket {
  String id = 'socket-id';
  final listeners = <String, Function>{};
  Map<String, dynamic> response;
  Map<String, dynamic>? sent;
  String? event;
  _Socket(this.response);
  void on(String event, Function callback) {
    listeners[event] = callback;
  }

  void off(String event) {
    listeners.remove(event);
  }

  void emit(String event, String payload) {
    this.event = event;
    sent = jsonDecode(payload) as Map<String, dynamic>;
    final command = sent!['Mutation'][0];
    if (command['Operacao'] != null) {
      for (final row in response['Mutation']) {
        row['Operacao'] = command['Operacao'].toString().toUpperCase();
        row['CodUsuario'] = command['CodUsuario'];
      }
    }
    listeners[sent!['ResponseIn']]!(jsonEncode({...responseIdentifiers(sent!), ...response}));
  }
}

void main() {
  for (final confirmed in [true, false]) {
    test('salvamento com documento incerto preserva confirmação do carrinho=$confirmed', () async {
      final socket = _Socket({
        'Mutation': [
          if (confirmed)
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 100,
              'CodCarrinho': 300,
              'CodCarrinhoPercurso': 200,
              'ItemCarrinhoPercurso': '00001',
              'Situacao': 'SEPARADO',
            },
        ],
      });
      final repository = CartSaveRepository(socket: socket, afterCart: (_, _, _) async => false);
      await expectLater(
        repository.save(_buildCartRoute(), 7, [_buildSeparationItemConsultation()]),
        throwsA(
          isA<DataFailure>()
              .having((e) => e.code, 'código', 'SAVE_UNCONFIRMED')
              .having((e) => e.message.contains('Carrinho salvo.'), 'confirmado', confirmed)
              .having((e) => e.message, 'aviso', contains('Não repita')),
        ),
      );
    });
  }
  test('preserva quatro casas na consulta, cópia e emissão do F12', () async {
    final socket = _Socket({
      'Mutation': [
        {
          'CodEmpresa': 1,
          'CodSepararEstoque': 100,
          'CodCarrinho': 300,
          'CodCarrinhoPercurso': 200,
          'ItemCarrinhoPercurso': '00001',
          'Situacao': 'SEPARADO',
        },
      ],
    });
    const amount = '99999999999999.9999';
    final item = SeparationItemConsultationModel.fromJson({
      ..._buildSeparationItemConsultation().toJson(),
      'Quantidade': amount,
    }).copyWith();
    expect(item.toJson()['Quantidade'], amount);
    expect(item.copyWith(quantidade: 1).toJson()['Quantidade'], '1.0000');
    await CartSaveRepository(socket: socket, afterCart: (_, _, _) async => true).save(_buildCartRoute(), 7, [item]);
    expect(socket.sent!['Mutation'][0]['Itens'][0]['Quantidade'], amount);
  });

  for (final valid in [true, false]) {
    test('should validate transactional save receipt when valid=$valid', () async {
      final socket = _Socket({
        'Mutation': [
          {
            'CodEmpresa': 1,
            'CodSepararEstoque': 100,
            'CodCarrinho': valid ? 300 : 301,
            'CodCarrinhoPercurso': 200,
            'ItemCarrinhoPercurso': '00001',
            'Situacao': 'SEPARADO',
          },
        ],
      });
      final reads = <(int, int, int)>[];
      final request = CartSaveRepository(
        afterCart: (company, document, route) async {
          reads.add((company, document, route));
          return true;
        },
        socket: socket,
      ).save(_buildCartRoute(), 7, [_buildSeparationItemConsultation()], version: 'A' * 64);
      if (valid) {
        await request;
      } else {
        await expectLater(request, throwsA(isA<DataFailure>()));
      }
      expect(reads, [(1, 100, 200)]);
      expect(socket.event, 'socket-id separacao.carrinho.salvar');
      expect(socket.sent!['Mutation'], [
        {
          'CodEmpresa': 1,
          'CodSepararEstoque': 100,
          'CodCarrinho': 300,
          'CodCarrinhoPercurso': 200,
          'ItemCarrinhoPercurso': '00001',
          'CodUsuario': 7,
          'Operacao': matches(RegExp(r'^[a-f0-9-]{14}4[a-f0-9-]{21}$')),
          'VersaoEdicao': 'A' * 64,
          'Itens': [
            {'Item': '00002', 'CodProduto': 10, 'Situacao': 'SP', 'Quantidade': '2.0000'},
          ],
        },
      ]);
      expect(socket.listeners, isEmpty);
    });
  }

  group('SaveSeparationCartUseCase', () {
    const params = SaveSeparationCartParams(
      codUsuarioInicio: 1,
      codCarrinho: 300,
      codEmpresa: 1,
      codCarrinhoPercurso: 200,
      itemCarrinhoPercurso: '00001',
      codSepararEstoque: 100,
    );
    Future<bool> accept(int physical, int shortages) async => true;
    late _Save save;
    late _InMemoryCartRepository carts;
    late _FakeProgressRepository progress;
    late _InMemoryCartRouteRepository stages;
    late List<SeparationItemConsultationModel> items;
    setUp(() {
      save = _Save();
      carts = _InMemoryCartRepository(item: _buildCart());
      progress = _FakeProgressRepository(
        item: SeparateProgressConsultationModel.fromJson({
          'CodEmpresa': 1,
          'CodSepararEstoque': 100,
          'Origem': 'OB',
          'CodOrigem': 100,
          'Situacao': 'SEPARANDO',
          'ProcessoSeparacao': 'S',
        }),
      );
      stages = _InMemoryCartRouteRepository(item: _buildCartRoute());
      save.onSave = (user) {
        stages.item = stages.item.copyWith(situacao: ExpeditionSituation.separado, codUsuarioFinalizacao: user);
      };
      items = [_buildSeparationItemConsultation()];
    });
    var generation = 1;
    SaveSeparationCartUseCase build({
      String Function()? version,
      BasicConsultationRepository<SeparateItemConsultationModel>? demand,
    }) => SaveSeparationCartUseCase(
      version: version == null ? null : (_) async => version(),
      generation: () => generation,
      repository: save,
      cartRouteInternshipRepository: stages,
      separationItemConsultationRepository: _FakeSeparationItemConsultationRepository(items: items),
      separateItemRepository: demand ?? _FakeSeparateItemConsultationRepository(items: [_buildSeparateItem()]),
      separateProgressRepository: progress,
      cartRepository: carts,
      userSessionService: FakeUserSessionService(),
    );
    test('F6 durante a confirmação bloqueia salvamento mesmo com itens iguais', () async {
      var version = 'A' * 64;
      final result = await build(version: () => version)(
        params,
        confirm: (_, _) async {
          version = 'B' * 64;
          return true;
        },
      );
      expect(result.isError(), isTrue);
      expect(save.calls, 0);
    });
    test('reconexão durante a confirmação impede salvar na nova sessão', () async {
      final result = await build()(
        params,
        confirm: (_, _) async {
          generation++;
          return true;
        },
      );
      expect(result.isError(), isTrue);
      expect(save.calls, 0);
    });

    test('should flag an inconsistent stage when a valid receipt arrives', () async {
      save.onSave = null;
      final result = await build()(params, confirm: accept);
      expect((result.exceptionOrNull() as SaveSeparationCartFailure).code, 'SAVE_UNCONFIRMED');
      expect(save.calls, 1);
    });

    test('should block a changed opening operator after rechecking history', () async {
      stages.item = stages.item.copyWith(codUsuarioInicio: 44);
      expect((await build()(params, confirm: accept)).isError(), isTrue);
      expect(stages.historyReads, 2);
      expect(save.calls, 0);
    });

    test('should freeze all active pages when the operator confirms', () async {
      items.addAll(
        List.generate(
          1500,
          (i) => items.first.copyWith(item: (10000 + i).toString(), situacao: ExpeditionItemSituation.quebraEstoque),
        ),
      );
      items.add(items.first.copyWith(item: '99999', situacao: ExpeditionItemSituation.cancelado));
      final result = await build()(
        params,
        confirm: (physical, shortages) async {
          expect((physical, shortages), (1, 1500));
          expect(save.calls, 0);
          items.clear();
          return true;
        },
      );
      expect(result.isSuccess(), isTrue);
      expect(save.sent, hasLength(1501));
      expect(save.sent.last.item, '11499');
      expect(save.sent.clear, throwsUnsupportedError);
    });

    test('should skip the mutation when confirmation is declined', () async {
      final result = await build()(params, confirm: (_, _) async => false);
      expect(result.isError(), isTrue);
      expect(save.calls, 0);
    });

    test('should requery once when first history belongs to another document', () async {
      stages.firstRead = stages.item.copyWith(codOrigem: 99);
      expect((await build()(params, confirm: accept)).isSuccess(), isTrue);
      expect(stages.historyReads, 2);
      expect(save.calls, 1);
    });

    for (final other in [
      _buildCartRoute().copyWith(
        codCarrinhoPercurso: 50,
        horaInicio: '10:30:00',
        situacao: ExpeditionSituation.separado,
      ),
      _buildCartRoute().copyWith(codCarrinhoPercurso: 50, situacao: ExpeditionSituation.separado),
      _buildCartRoute().copyWith(codCarrinhoPercurso: 50, horaInicio: '09:00:00'),
      _buildCartRoute().copyWith(item: '00002', situacao: ExpeditionSituation.separado),
      _buildCartRoute().copyWith(item: '00003', horaInicio: '25:20:10', situacao: ExpeditionSituation.separado),
    ]) {
      test('should block history before confirmation when stage is ${other.item} at ${other.horaInicio}', () async {
        stages.history.add(other);
        var asked = false;
        final result = await build()(params, confirm: (_, _) async => asked = true);
        expect((result.exceptionOrNull() as SaveSeparationCartFailure).code, '50092');
        expect(asked, isFalse);
        expect(save.calls, 0);
      });
    }

    test('should allow a lower route when higher route closed earlier', () async {
      stages.history.add(
        stages.item.copyWith(codCarrinhoPercurso: 300, horaInicio: '09:30:00', situacao: ExpeditionSituation.separado),
      );
      expect((await build()(params, confirm: accept)).isSuccess(), isTrue);
    });

    test('should preserve QE when saving a shortage-only cart', () async {
      items[0] = items.first.copyWith(situacao: ExpeditionItemSituation.quebraEstoque);
      expect((await build()(params, confirm: accept)).isSuccess(), isTrue);
      expect(save.sent.single.situacao, ExpeditionItemSituation.quebraEstoque);
      expect(save.calls, 1);
    });
    for (final excess in [false, true]) {
      test('valida demanda com diferença de 0,0001 no limite decimal (excesso=$excess)', () async {
        items[0] = SeparationItemConsultationModel.fromJson({
          ...items.single.toJson(),
          'Quantidade': '99999999999999.9999',
        });
        final demand = _FakeSeparateItemConsultationRepository(
          items: [
            SeparateItemConsultationModel.fromJson({
              ..._buildSeparateItem().toJson(),
              'Quantidade': excess ? '99999999999999.9998' : '99999999999999.9999',
            }),
          ],
        );
        final result = await build(demand: demand)(params, confirm: accept);
        expect(result.isError(), excess);
        expect(save.calls, excess ? 0 : 1);
        if (excess) expect((result.exceptionOrNull() as SaveSeparationCartFailure).details, contains('0.0001'));
      });
    }
    test('should block residual FN even with SP and CA in the same stage', () async {
      items[0] = items.single.copyWith(quantidade: 0.1);
      items.add(items.first.copyWith(item: '00003', quantidade: 0.2, situacao: ExpeditionItemSituation.finalizado));
      items.add(items.first.copyWith(item: '00004', situacao: ExpeditionItemSituation.cancelado));
      final demand = _FakeSeparateItemConsultationRepository(
        items: [
          SeparateItemConsultationModel.fromJson({
            ..._buildSeparateItem().toJson(),
            'Quantidade': '0.3000',
            'QuantidadeSeparacao': '0.3000',
          }),
        ],
      );
      expect((await build(demand: demand)(params, confirm: accept)).isError(), isTrue);
      expect(save.calls, 0);
    });
    test('should reject excess before sending', () async {
      final result = await build(
        demand: _FakeSeparateItemConsultationRepository(
          items: [
            SeparateItemConsultationModel.fromJson({
              ..._buildSeparateItem().toJson(),
              'Quantidade': '10',
              'QuantidadeSeparacao': '8',
              'QuantidadeFaltaEstoque': '3',
            }),
          ],
        ),
      )(params, confirm: accept);
      expect(result.exceptionOrNull().toString(), contains('Separado mais falta'));
      expect(save.calls, 0);
    });
    test('should reject a different cart or duplicated item before sending', () async {
      stages.item = stages.item.copyWith(codCarrinho: 301);
      expect((await build()(params, confirm: accept)).isError(), isTrue);
      stages.item = _buildCartRoute();
      items.add(items.first);
      expect((await build()(params, confirm: accept)).isError(), isTrue);
      expect(save.calls, 0);
    });
    test('CART_PENDING não atribui sucesso a uma chamada bloqueada', () async {
      save.onSave = (user) {
        stages.item = stages.item.copyWith(
          situacao: ExpeditionSituation.separado,
          codUsuarioFinalizacao: user,
          nomeUsuarioFinalizacao: 'Teste',
          dataFinalizacao: DateTime(2026),
          horaFinalizacao: '10:20:00',
        );
        carts.item = carts.item.copyWith(situacao: ExpeditionCartSituation.separado);
        items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
        throw DataFailure(message: 'Pendente', code: 'CART_PENDING');
      };
      final result = await build()(params, confirm: accept);
      expect((result.exceptionOrNull() as SaveSeparationCartFailure).code, 'CART_PENDING');
    });
    for (final code in ['50090', '50091', '50092']) {
      test('should preserve conflict $code without retrying', () async {
        save.onSave = (_) => throw DataFailure(message: 'Conflito', code: code);
        final result = await build()(params, confirm: accept);
        expect((result.exceptionOrNull() as SaveSeparationCartFailure).code, code);
        expect(save.calls, 1);
      });
    }
    test('should not confirm an older stage after a cart was reused on a lower route', () async {
      save.onSave = (user) {
        stages.item = stages.item.copyWith(
          situacao: ExpeditionSituation.separado,
          codUsuarioFinalizacao: user,
          nomeUsuarioFinalizacao: 'Teste',
          dataFinalizacao: DateTime(2026),
          horaFinalizacao: '10:20:00',
        );
        stages.history.add(stages.item.copyWith(codCarrinhoPercurso: 50, horaInicio: '10:30:00'));
        items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
        throw TimeoutException('timeout');
      };
      final result = await build()(params, confirm: accept);
      expect((result.exceptionOrNull() as SaveSeparationCartFailure).code, 'SAVE_UNCONFIRMED');
      expect(save.calls, 1);
    });
    test('should accept only one simultaneous submission for the stage', () async {
      final useCase = build();
      final results = await Future.wait([useCase(params, confirm: accept), useCase(params, confirm: accept)]);
      expect(results.where((r) => r.isSuccess()), hasLength(1));
      expect(save.calls, 1);
    });
    test('CP após queda aceita cadastro LIBERADO pela armazenagem com estágio SEPARADO e físico FN', () async {
      progress.item = SeparateProgressConsultationModel.fromJson({...progress.item.toJson(), 'Origem': 'CP'});
      save.onSave = (user) {
        stages.item = stages.item.copyWith(
          situacao: ExpeditionSituation.separado,
          codUsuarioFinalizacao: user,
          nomeUsuarioFinalizacao: 'Teste',
          dataFinalizacao: DateTime(2026),
          horaFinalizacao: '10:20:00',
        );
        carts.item = carts.item.copyWith(situacao: ExpeditionCartSituation.liberado);
        progress.item = SeparateProgressConsultationModel.fromJson({
          ...progress.item.toJson(),
          'Situacao': 'SEPARADO',
          'ProcessoSeparacao': 'N',
        });
        items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
        throw TimeoutException('timeout');
      };
      final result = await build()(params, confirm: accept);
      expect(result.isSuccess(), isTrue);
      expect(save.calls, 1);
    });
    for (final status in [ExpeditionCartSituation.liberado, ExpeditionCartSituation.emSeparacao]) {
      test('OB não aceita cadastro ${status.code} após queda', () async {
        progress.item = SeparateProgressConsultationModel.fromJson({...progress.item.toJson(), 'Origem': 'OB'});
        save.onSave = (user) {
          stages.item = stages.item.copyWith(
            situacao: ExpeditionSituation.separado,
            codUsuarioFinalizacao: user,
            nomeUsuarioFinalizacao: 'Teste',
            dataFinalizacao: DateTime(2026),
            horaFinalizacao: '10:20:00',
          );
          carts.item = carts.item.copyWith(situacao: status);
          items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
          throw TimeoutException('timeout');
        };
        expect((await build()(params, confirm: accept)).isError(), isTrue);
        expect(save.calls, 1);
      });
    }
    test('estágio e físicos confirmados não ocultam documento incerto', () async {
      save.onSave = (user) {
        stages.item = stages.item.copyWith(
          situacao: ExpeditionSituation.separado,
          codUsuarioFinalizacao: user,
          nomeUsuarioFinalizacao: 'Teste',
          dataFinalizacao: DateTime(2026),
          horaFinalizacao: '10:20:00',
        );
        items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
        throw CartReconciliationFailure(cartConfirmed: true, code: 'SAVE_UNCONFIRMED', outcome: 'Carrinho salvo.');
      };
      final result = await build()(params, confirm: accept);
      expect(
        result.exceptionOrNull(),
        isA<SaveSeparationCartFailure>().having((e) => e.message, 'aviso', contains('Recarregue a separação')),
      );
      expect(save.calls, 1);
    });
    for (final committed in [true, false]) {
      test('should verify a lost receipt when committed=$committed', () async {
        save.onSave = (user) {
          if (committed) {
            carts.item = carts.item.copyWith(situacao: ExpeditionCartSituation.separado);
            stages.item = stages.item.copyWith(
              situacao: ExpeditionSituation.separado,
              codUsuarioFinalizacao: user,
              nomeUsuarioFinalizacao: 'Teste',
              dataFinalizacao: DateTime(2026),
              horaFinalizacao: '10:20:00',
            );
            items[0] = items.single.copyWith(situacao: ExpeditionItemSituation.finalizado);
          }
          throw TimeoutException('timeout');
        };
        final result = await build()(params, confirm: accept);
        expect(result.isSuccess(), committed);
        expect(save.calls, 1);
      });
    }
    test('should time out without saving when demand cannot be read', () {
      FakeAsync().run((async) {
        final useCase = build(demand: _HangingSeparateItemConsultationRepository(items: [_buildSeparateItem()]));
        SaveSeparationCartFailure? failure;
        useCase(params, confirm: accept).then((r) {
          failure = r.exceptionOrNull() as SaveSeparationCartFailure?;
        });
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 11));
        expect(failure, isNotNull);
        expect(save.calls, 0);
      });
    });
  });
}

class _InMemoryCartRouteRepository implements BasicRepository<ExpeditionCartRouteInternshipModel> {
  _InMemoryCartRouteRepository({required this.item});

  ExpeditionCartRouteInternshipModel item;
  final history = <ExpeditionCartRouteInternshipModel>[];
  int historyReads = 0;
  ExpeditionCartRouteInternshipModel? firstRead;

  @override
  Future<List<ExpeditionCartRouteInternshipModel>> delete(ExpeditionCartRouteInternshipModel entity) async => [entity];

  @override
  Future<List<ExpeditionCartRouteInternshipModel>> insert(ExpeditionCartRouteInternshipModel entity) async => [entity];

  @override
  Future<List<ExpeditionCartRouteInternshipModel>> select(QueryBuilder queryBuilder) async {
    if (!queryBuilder.shouldFetchAllPages) return [item];
    historyReads++;
    return [if (historyReads == 1) firstRead ?? item else item, ...history];
  }

  @override
  Future<List<ExpeditionCartRouteInternshipModel>> update(ExpeditionCartRouteInternshipModel entity) async {
    item = entity;
    return [entity];
  }
}

class _InMemoryCartRepository implements BasicRepository<ExpeditionCartModel> {
  _InMemoryCartRepository({required this.item});

  ExpeditionCartModel item;

  @override
  Future<List<ExpeditionCartModel>> delete(ExpeditionCartModel entity) async => [entity];

  @override
  Future<List<ExpeditionCartModel>> insert(ExpeditionCartModel entity) async => [entity];

  @override
  Future<List<ExpeditionCartModel>> select(QueryBuilder queryBuilder) async => [item];

  @override
  Future<List<ExpeditionCartModel>> update(ExpeditionCartModel entity) async {
    fail('Unexpected individual cart update');
  }
}

class _HangingSeparateItemConsultationRepository implements BasicConsultationRepository<SeparateItemConsultationModel> {
  _HangingSeparateItemConsultationRepository({required this.items});

  final List<SeparateItemConsultationModel> items;

  @override
  Future<List<SeparateItemConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async {
    await Future<void>.delayed(const Duration(days: 1));
    return List<SeparateItemConsultationModel>.from(items);
  }
}

class _FakeSeparationItemConsultationRepository
    implements BasicConsultationRepository<SeparationItemConsultationModel> {
  _FakeSeparationItemConsultationRepository({required this.items});

  final List<SeparationItemConsultationModel> items;

  @override
  Future<List<SeparationItemConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async {
    expect(queryBuilder.shouldFetchAllPages, isTrue);
    return items;
  }
}

class _FakeSeparateItemConsultationRepository implements BasicConsultationRepository<SeparateItemConsultationModel> {
  _FakeSeparateItemConsultationRepository({required this.items});

  final List<SeparateItemConsultationModel> items;

  @override
  Future<List<SeparateItemConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async {
    expect(queryBuilder.shouldFetchAllPages, isTrue);
    return items;
  }
}

class _FakeProgressRepository implements BasicConsultationRepository<SeparateProgressConsultationModel> {
  _FakeProgressRepository({required this.item});

  SeparateProgressConsultationModel item;

  @override
  Future<List<SeparateProgressConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async => [item];
}

ExpeditionCartRouteInternshipModel _buildCartRoute() {
  return ExpeditionCartRouteInternshipModel(
    codEmpresa: 1,
    codCarrinhoPercurso: 200,
    item: '00001',
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 100,
    codPercursoEstagio: 1,
    codCarrinho: 300,
    situacao: ExpeditionSituation.separando,
    dataInicio: DateTime(2026, 1, 1),
    horaInicio: '10:00:00',
    codUsuarioInicio: 1,
    nomeUsuarioInicio: 'User',
  );
}

ExpeditionCartModel _buildCart() {
  return ExpeditionCartModel(
    codEmpresa: 1,
    codCarrinho: 300,
    descricao: 'Carrinho Teste',
    ativo: Situation.ativo,
    codigoBarras: '123',
    situacao: ExpeditionCartSituation.emSeparacao,
  );
}

SeparationItemConsultationModel _buildSeparationItemConsultation() {
  return SeparationItemConsultationModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    item: '00002',
    sessionId: 'session',
    situacao: ExpeditionItemSituation.separado,
    codCarrinho: 300,
    nomeCarrinho: 'Carrinho',
    codigoBarrasCarrinho: '123',
    codCarrinhoPercurso: 200,
    itemCarrinhoPercurso: '00001',
    codProduto: 10,
    nomeProduto: 'Produto',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codSeparador: 1,
    nomeSeparador: 'User',
    dataSeparacao: DateTime(2026, 1, 1),
    horaSeparacao: '10:00:00',
    quantidade: 2,
  );
}

SeparateItemConsultationModel _buildSeparateItem() {
  return SeparateItemConsultationModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    item: '1',
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 100,
    codProduto: 10,
    nomeProduto: 'Produto',
    ativo: Situation.ativo,
    codTipoProduto: '1',
    codUnidadeMedida: 'UN',
    nomeUnidadeMedida: 'Unidade',
    codGrupoProduto: 1,
    nomeGrupoProduto: 'Grupo',
    codLocalArmazenagem: 1,
    nomeLocaArmazenagem: 'Local',
    quantidade: 10,
    quantidadeInterna: 10,
    quantidadeExterna: 0,
    quantidadeSeparacao: 2,
    unidadeMedidas: [
      SeparateItemUnidadeMedidaConsultationModel(
        codEmpresa: 1,
        codSepararEstoque: 100,
        item: '1',
        codProduto: 10,
        itemUnidadeMedida: '1',
        codUnidadeMedida: 'UN',
        unidadeMedidaDescricao: 'Unidade',
        unidadeMedidaPadrao: Situation.ativo,
        tipoFatorConversao: TipoFatorConversao.multiplicacao,
        fatorConversao: 1,
      ),
    ],
  );
}
