import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/services/operator_access.dart';
import '../../mocks/separate_item_model_mock.dart' show createTestItem;
import 'dart:async';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:data7_expedicao/data/services/user_session_service.dart';
import '../../support/fake_user_session_service.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/data/services/pending_cart_review.dart';
import 'package:data7_expedicao/domain/models/separation_finalization.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_check_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/data/services/cart_cancellation_events.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';

class _Socket extends Fake implements ISocketConnectionPort {
  @override
  String? userId = 'operador';
  @override
  bool isConnected = true;
  void Function()? callback;
  @override
  void addListener(void Function() listener) => callback = listener;
  @override
  void removeListener(void Function() listener) => callback = null;
  void connectState(bool connected) {
    isConnected = connected;
    callback?.call();
  }
}

class _Table<T> extends Fake implements BasicRepository<T> {
  _Table(this.rows);
  final List<T> rows;
  @override
  Future<List<T>> select(QueryBuilder queryBuilder) async {
    if (T == SeparationItemModel) expect(queryBuilder.shouldFetchAllPages, isTrue);
    return rows.toList();
  }
}

class _Routes extends Fake implements BasicRepository<ExpeditionCartRouteModel> {
  late ExpeditionCartRouteModel row;
  final history = <ExpeditionCartRouteModel>[];
  QueryBuilder? query;
  @override
  Future<List<ExpeditionCartRouteModel>> select(QueryBuilder queryBuilder) async {
    query = queryBuilder;
    return [row, if (queryBuilder.shouldFetchAllPages) ...history];
  }
}

class _Events extends Fake implements EventService {
  final listeners = <String, EventListenerModel>{};
  int subscriptions = 0;
  @override
  void subscribe(String eventName, EventListenerModel listener) {
    expect(
      listener.allEvent,
      const {
        'separacao.falta.registro.listen',
        'separacao.falta.correcao.listen',
        'separacao.item.delete.listen',
        'separacao.finalizar.listen',
        'separar.update.listen',
        'separacao.cancelamento.listen',
        'conferencia.carrinho.agrupar.listen',
        'conferencia.carrinho.desagrupar.listen',
        'separacao.carrinho.salvar.listen',
        'separacao.carrinho.cancelar.listen',
      }.contains(eventName),
    );
    listeners[eventName] = listener;
    subscriptions++;
  }

  @override
  void unsubscribe(String listenerId) {
    listeners.removeWhere((_, l) => l.id == listenerId);
  }
}

class _Query<T extends Object> implements BasicConsultationRepository<T> {
  T row;
  QueryBuilder? lastQuery;
  int reads = 0;
  _Query(this.row);
  final extra = <T>[];
  final byDocument = <int, T>{};
  void Function()? beforeRead;
  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async {
    reads++;
    beforeRead?.call();
    lastQuery = queryBuilder;
    for (final p in queryBuilder.params) {
      if (p.key == 'CodSepararEstoque' && byDocument.containsKey(p.value)) return [byDocument[p.value]!];
    }
    return [row, ...extra];
  }
}

void _conferenceTests({required bool cancellation}) {
  final action = cancellation ? 'cancelar' : 'salvar';
  group('Conferência remota - $action', () {
    final channel = 'conferencia.carrinho.$action.listen';
    final receipt = {
      'CodEmpresa': 1,
      'CodConferir': 20,
      'CodCarrinho': 5,
      'CodCarrinhoPercurso': 6,
      'ItemCarrinhoPercurso': '00003',
      'CodUsuario': 7,
      'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
      'Situacao': cancellation ? 'CANCELADA' : 'CONFERIDO',
      if (cancellation) 'ItensCancelados': 0 else 'ItensFinalizados': 2,
    };
    final stage = ExpeditionCartRouteInternshipConsultationModel.fromJson({
      ...receipt,
      'Origem': 'CO',
      'CodOrigem': 20,
      'Item': '00003',
      'NomeCarrinho': 'Azul',
    });
    late _Events events;
    late _Query<ExpeditionCartRouteInternshipConsultationModel> stages;
    late _Query<SeparateConsultationModel> documents;
    late List<BasicEventModel> updates;
    setUp(() {
      events = _Events();
      stages = _Query(stage);
      documents = _Query(SeparateConsultationModel.fromJson({'DataEmissao': '2026-12-12'}));
      updates = [];
      final service = CartCancellationEvents(events, stages, documents);
      for (final cart in [true, false]) {
        service.add(
          EventListenerModel(id: cart.toString(), event: Event.update, callback: updates.add),
          cart: cart,
        );
      }
    });
    void emit({String? session = 'desktop', Map<String, Object> changes = const {}, String response = 'r1'}) {
      events.listeners[channel]!.callback(
        BasicEventModel.create(
          session: session,
          data: {
            'ResponseIn': response,
            'Mutation': [
              {...receipt, ...changes},
            ],
          },
        ),
      );
    }

    test('relê somente o estágio exato e deduplica pela operação', () async {
      emit();
      emit(response: 'r2');
      await Future<void>.delayed(Duration.zero);
      expect(stages.reads, 1);
      expect(
        {for (final p in stages.lastQuery!.params) p.key: p.value},
        {'CodEmpresa': 1, 'CodCarrinhoPercurso': 6, 'Item': '00003'},
      );
      expect(documents.reads, 0);
      expect(updates.single.session, 'desktop');
      expect(updates.single.data, {
        'Mutation': [stage.toJson()],
      });
    });
    if (cancellation) {
      test('aceita cancelamento com leituras e rejeita estágio ainda conferido', () async {
        stages.row = ExpeditionCartRouteInternshipConsultationModel.fromJson({
          ...stage.toJson(),
          'Situacao': 'CONFERIDO',
        });
        emit(changes: {'ItensCancelados': 519});
        await Future<void>.delayed(Duration.zero);
        expect(updates, isEmpty);
        stages.row = stage;
        emit(changes: {'ItensCancelados': 519});
        await Future<void>.delayed(Duration.zero);
        expect(stages.reads, 2);
        expect(updates.single.data, {
          'Mutation': [stage.toJson()],
        });
        expect(documents.reads, 0);
      });
    }
    test('ignora sessão ausente e recibos incompletos ou incompatíveis', () async {
      emit(session: null);
      emit(response: ' ');
      for (final changes in [
        {'Operacao': 'invalida'},
        {'ItensFinalizados': 0},
        {'ItensCancelados': -1},
        {'ItensCancelados': '0'},
        {'CodUsuario': -1},
        {'ItemCarrinhoPercurso': '00000'},
        {'CodConferir': '20'},
        {'Itens': []},
        {'Situacao': 'CONFERINDO'},
      ]) {
        emit(changes: changes);
      }
      await Future<void>.delayed(Duration.zero);
      expect(stages.reads, 0);
      expect(documents.reads, 0);
      expect(updates, isEmpty);
    });
    test('não publica estágio divergente e permite nova releitura ao receber outro aviso', () async {
      stages.row = stage.copyWith(codOrigem: 21);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(updates, isEmpty);
      stages.row = stage;
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(stages.reads, 2);
      expect(updates, hasLength(1));
      expect(documents.reads, 0);
    });
  });
}

class _Receipts extends Fake implements ISeparationFinalizationRepository {
  SeparationFinalization? row;
  int reads = 0;
  @override
  Future<SeparationFinalization?> receipt(int company, int document) async {
    reads++;
    return row;
  }
}

void main() {
  test('revisão F9 exige documento exato e propaga falha sem rota ativa', () async {
    final docs = _Query(
      SeparateConsultationModel.fromJson({
        'CodEmpresa': 1,
        'CodSepararEstoque': 5,
        'DataEmissao': '2026-12-12',
        'Situacao': 'SEPARANDO',
      }),
    );
    final service = CartCancellationEvents(
      _Events(),
      _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
      docs,
    );
    await service.refreshBalance(1, 5, requireConfirmation: true);
    await expectLater(service.refreshBalance(1, 6, requireConfirmation: true), throwsStateError);
    docs.beforeRead = () => throw StateError('offline');
    await expectLater(service.refreshBalance(1, 5, requireConfirmation: true), throwsStateError);
    expect(docs.reads, 3);
  });
  test('SP local confirma a linha sem zerar a fila e a recuperação exige grade completa', () async {
    final service = CartCancellationEvents(
      _Events(),
      _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
      _Query(
        SeparateConsultationModel.fromJson({
          'CodEmpresa': 1,
          'CodSepararEstoque': 5,
          'DataEmissao': '2026-12-12',
          'Situacao': 'SEPARANDO',
        }),
      ),
    );
    final line = createTestItem().copyWith(codSepararEstoque: 5);
    final calls = <String>[];
    service.add(
      EventListenerModel(
        id: 'picking',
        event: Event.update,
        callback: (_) {},
        refreshScan: (row) async {
          expect(row, same(line));
          calls.add('linha');
        },
        refreshBalance: (_, _) async => calls.add('grade'),
      ),
      cart: true,
    );
    await expectLater(service.refreshBalance(2, 5, localScan: line, requireConfirmation: true), throwsStateError);
    await service.refreshBalance(1, 5, localScan: line, requireConfirmation: true);
    await service.refreshBalance(1, 5, requireConfirmation: true);
    expect(calls, ['linha', 'grade']);
  });

  test('should retain refresh until every affected screen confirms success', () async {
    final docs = _Query(
      SeparateConsultationModel.fromJson({
        'CodEmpresa': 1,
        'CodSepararEstoque': 5,
        'DataEmissao': '2026-12-12',
        'Situacao': 'SEPARANDO',
      }),
    );
    final service = CartCancellationEvents(
      _Events(),
      _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
      docs,
    );
    final retried = Completer<void>();
    var calls = 0;
    var failed = true;
    service.add(
      EventListenerModel(
        id: 'cart',
        event: Event.update,
        callback: (_) {},
        refreshBalance: (company, document) async {
          expect((company, document), (1, 5));
          await Future<void>.delayed(Duration.zero);
          calls++;
          if (calls == 3) retried.complete();
          if (failed) throw StateError('offline');
        },
      ),
      cart: true,
    );
    await expectLater(service.refreshBalance(1, 5, requireConfirmation: true), throwsStateError);
    expect(calls, 1);
    await service.refreshBalance(1, 5, source: 'desktop');
    await retried.future;
    await Future<void>.delayed(Duration.zero);
    expect(calls, 3);
    failed = false;
    await service.retryPendingBalances();
    await service.retryPendingBalances();
    expect(calls, 4);
  });

  test('falha remota mantém releitura para reconexão sem novo aviso ou escrita', () async {
    final docs = _Query(
      SeparateConsultationModel.fromJson({
        'CodEmpresa': 1,
        'CodSepararEstoque': 5,
        'DataEmissao': '2026-12-12',
        'Situacao': 'SEPARANDO',
      }),
    );
    final service = CartCancellationEvents(
      _Events(),
      _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
      docs,
    );
    var updates = 0;
    service.add(EventListenerModel(id: 'list', event: Event.update, callback: (_) => updates++), cart: false);
    var failures = 0;
    docs.beforeRead = () {
      failures++;
      throw StateError('offline');
    };
    await service.refreshBalance(1, 5, source: 'desktop');
    await Future<void>.delayed(Duration.zero);
    expect(failures, 2);
    expect(updates, 0);
    docs.beforeRead = null;
    await service.retryPendingBalances();
    await service.retryPendingBalances();
    expect(updates, 1);
  });
  test('SP e saldo da mesma bipagem remota geram uma única recarga', () async {
    final events = _Events();
    final recovered = <(int, int)>[];
    CartCancellationEvents(
      events,
      _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
      _Query(SeparateConsultationModel.fromJson({'DataEmissao': '2026-12-12'})),
      session: () => 'local',
      recoverDocument: (c, d) async => recovered.add((c, d)),
    ).monitorGrouping();
    for (final source in ['local', 'desktop']) {
      for (final channel in ['separar.item.consulta.update.listen', 'separacao.item.insert.listen']) {
        events.listeners[channel]!.callback(
          BasicEventModel.create(
            session: source,
            data: {
              'ResponseIn': 'r',
              'Mutation': [
                {
                  'CodEmpresa': 1,
                  'CodSepararEstoque': 5,
                  'CodProduto': 2,
                  'Item': channel.contains('insert') ? '00001' : '00002',
                  if (channel.contains('insert')) 'Situacao': 'SP',
                },
                if (!channel.contains('insert'))
                  {'CodEmpresa': 1, 'CodSepararEstoque': 5, 'CodProduto': 2, 'Item': '00003'},
              ],
            },
          ),
        );
      }
    }
    await Future<void>.delayed(Duration.zero);
    expect(recovered, [(1, 5)]);
  });
  for (final channel in [
    'separacao.falta.registro.listen',
    'separacao.falta.correcao.listen',
    'separacao.item.delete.listen',
  ]) {
    test('$channel atualiza telas sem pendência e ignora a repetição', () async {
      final events = _Events();
      final docs = _Query(
        SeparateConsultationModel.fromJson({
          'CodEmpresa': 1,
          'CodSepararEstoque': 5,
          'DataEmissao': '2026-12-12',
          'Situacao': 'SEPARANDO',
        }),
      );
      final service = CartCancellationEvents(
        events,
        _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
        docs,
      );
      final updates = <Map>[];
      for (final cart in [true, false]) {
        service.add(
          EventListenerModel(id: 'view$cart', event: Event.update, callback: (event) => updates.add(event.data!)),
          cart: cart,
        );
      }
      final notify = events.listeners[channel]!.callback;
      final event = BasicEventModel.create(
        session: 'desktop',
        data: {
          'ResponseIn': 'r',
          'Mutation': [
            {
              'CodEmpresa': 1,
              'CodSepararEstoque': 5,
              'Item': '00001',
              if (channel.contains('delete')) 'Situacao': 'QE' else 'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
            },
          ],
        },
      );
      notify(event);
      notify(event);
      await Future<void>.delayed(Duration.zero);
      expect(updates, hasLength(2));
      expect(updates.first['BulkSeparation'], {'CodEmpresa': 1, 'CodSepararEstoque': 5, 'Falta': true});
      expect(updates.last['Mutation'].single['CodSepararEstoque'], 5);
      expect(docs.reads, 1);
    });
    test('$channel revalida uma vez em segundo plano e rejeita aviso incompleto', () async {
      final events = _Events();
      final recovered = <(int, int)>[];
      CartCancellationEvents(
        events,
        _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
        _Query(SeparateConsultationModel.fromJson({'DataEmissao': '2026-12-12'})),
        recoverDocument: (company, doc) async => recovered.add((company, doc)),
      ).monitorGrouping();
      final deletion = channel.contains('delete');
      void send(bool valid) => events.listeners[channel]!.callback(
        BasicEventModel.create(
          session: 'desktop',
          data: {
            'ResponseIn': 'r',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 5,
                'Item': '00001',
                if (deletion)
                  'Situacao': valid ? 'QE' : 'SP'
                else
                  'Operacao': valid ? '1b37ae03-588c-4e79-be98-7de14217b8a5' : 'invalida',
              },
            ],
          },
        ),
      );
      send(false);
      expect(recovered, isEmpty);
      send(true);
      send(true);
      expect(recovered, [(1, 5)]);
    });
  }
  for (final action in ['agrupar', 'desagrupar']) {
    test('aviso de $action revisa origens e destino uma vez e rejeita recibo parcial', () async {
      final events = _Events();
      final recovered = <Set<int>>[];
      final service = CartCancellationEvents(
        events,
        _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
        _Query(SeparateConsultationModel.fromJson({'DataEmissao': '2026-12-12'})),
        recoverCarts: (company, carts) async {
          expect(company, 1);
          recovered.add(carts);
        },
      );
      service.add(EventListenerModel(id: 'group', event: Event.update, callback: (_) {}), cart: true);
      final listener = events.listeners['conferencia.carrinho.$action.listen']!;
      final sources = [
        {'CodCarrinho': 5, 'ItemCarrinhoPercurso': '00001', 'ItemAgrupamento': '00009'},
        {'CodCarrinho': 6, 'ItemCarrinhoPercurso': '00002', 'ItemAgrupamento': '00010'},
      ];
      void send(List<Map<String, Object>> origins) => listener.callback(
        BasicEventModel.create(
          session: 'desktop',
          data: {
            'ResponseIn': 'r',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodConferir': 20,
                'CodCarrinhoPercurso': 9,
                'CodUsuario': 3,
                'CodCarrinhoAgrupador': 8,
                'ItemDestino': '00003',
                'Todos': true,
                'Origens': origins,
                'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
                'Situacao': action == 'agrupar' ? 'AGRUPADO' : 'CONFERIDO',
              },
            ],
          },
        ),
      );
      send([]);
      send([sources.first, sources.first]);
      send([
        {...sources.first, 'CodCarrinho': 8},
      ]);
      expect(recovered, isEmpty);
      send(sources);
      send(sources);
      expect(recovered.single, {5, 6, 8});
      service.remove('group');
      expect(events.listeners, isEmpty);
      service.monitorGrouping();
      service.monitorGrouping();
      service.add(EventListenerModel(id: 'screen', event: Event.update, callback: (_) {}), cart: true);
      service.remove('screen');
      expect(events.listeners.length, 7);
      final background = events.listeners['conferencia.carrinho.$action.listen']!;
      background.callback(
        BasicEventModel.create(
          session: 'desktop',
          data: {
            'ResponseIn': 'r2',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodConferir': 20,
                'CodCarrinhoPercurso': 9,
                'CodUsuario': 3,
                'CodCarrinhoAgrupador': 8,
                'ItemDestino': '00003',
                'Todos': true,
                'Origens': sources,
                'Operacao': '2b37ae03-588c-4e79-be98-7de14217b8a5',
                'Situacao': action == 'agrupar' ? 'AGRUPADO' : 'CONFERIDO',
              },
            ],
          },
        ),
      );
      expect(recovered, hasLength(2));
    });
  }
  test('reconexão sem aviso relê estágio e valida edição só enquanto aberto', () async {
    final stage = ExpeditionCartRouteInternshipConsultationModel.fromJson({
      'CodEmpresa': 1,
      'CodOrigem': 12,
      'CodCarrinho': 3,
      'CodCarrinhoPercurso': 6,
      'Item': '00001',
      'Origem': 'SE',
      'Ativo': 'S',
      'CodUsuarioInicio': 5,
      'DataInicio': '2026-12-12',
      'HoraInicio': '12:00:00',
      'Situacao': 'SEPARANDO',
    });
    final stages = _Query(stage);
    var reads = 0;
    final guard = CartEditGuard(stages, (key) async {
      reads++;
      return 'A' * 64;
    });
    final closed = stage.copyWith(
      situacao: ExpeditionSituation.separado,
      dataFinalizacao: stage.dataInicio,
      horaFinalizacao: '13:00:00',
      codUsuarioFinalizacao: 5,
    );
    expect(await guard.refresh(closed), same(stage));
    stages.row = closed;
    expect(await guard.refresh(stage), same(closed));
    expect(reads, 1);
    stages.row = stage.copyWith(codUsuarioInicio: 7);
    await expectLater(guard.refresh(stage), throwsA(anything));
  });

  group('F12 remoto de conferência', () {
    late _Receipts receipts;
    const channel = 'conferencia.finalizar.listen';
    const receipt = {
      'CodEmpresa': 1,
      'CodConferir': 20,
      'CodSepararEstoque': 12,
      'CodCarrinhoPercurso': 6,
      'CodUsuario': 7,
      'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
      'Situacao': 'CONFERIDO',
    };
    const context = {
      ...receipt,
      'Origem': 'SE',
      'CodOrigem': 12,
      'DataInicio': '2026-12-12',
      'DataLancamento': '2026-12-12',
    };
    late _Events events;
    late _Socket socket;
    late _Routes routes;
    final erpAudit = _Table(<ExpeditionCancellationModel>[]);
    final headers = _Table(<SeparateModel>[]);
    const documentAudit = {
      ...context,
      'CodCancelamento': 5,
      'CodUsuarioCancelamento': 7,
      'CodMotivoCancelamento': 2,
      'DataCancelamento': '2026-12-12',
      'HoraCancelamento': '12:12:12',
    };
    final cancelledHeader = {...documentAudit, 'Origem': 'OB', 'Data': '2026-12-11', 'Situacao': 'CANCELADA'};
    late _Query<ExpeditionCheckConsultationModel> checks;
    late _Query<SeparateConsultationModel> documents;
    late CartCancellationEvents service;
    late List<BasicEventModel> list, detail;
    void subscribe() {
      service.add(EventListenerModel(id: 'list', event: Event.update, callback: list.add), cart: false);
      service.add(EventListenerModel(id: 'detail', event: Event.update, callback: detail.add), cart: true);
    }

    setUp(() {
      events = _Events();
      socket = _Socket();
      routes = _Routes()..row = ExpeditionCartRouteModel.fromJson(context);
      erpAudit.rows.clear();
      headers.rows.clear();
      checks = _Query(ExpeditionCheckConsultationModel.fromJson(context));
      documents = _Query(
        SeparateConsultationModel.fromJson({
          ...receipt,
          'Origem': 'OB',
          'DataEmissao': '2026-12-12',
          'Situacao': 'SEPARADO',
        }),
      );
      service = CartCancellationEvents(
        events,
        _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
        documents,
        finalizations: DocumentFinalizationEvents(
          events,
          socket,
          checks,
          routes,
          documents,
          receipts = _Receipts(),
          cancellationAudit: erpAudit,
          cancellationHeaders: headers,
        ),
      );
      list = [];
      detail = [];
      subscribe();
    });
    void emit([Map<String, Object> changes = const {}]) {
      events.listeners[channel]!.callback(
        BasicEventModel.create(
          session: 'desktop',
          data: {
            'ResponseIn': 'r1',
            'Mutation': [
              {...receipt, ...changes},
            ],
          },
        ),
      );
    }

    void emitSe(Map<String, Object> row) {
      events.listeners['separacao.finalizar.listen']!.callback(
        BasicEventModel.create(
          session: 'desktop',
          data: {
            'ResponseIn': 'r',
            'Mutation': [row],
          },
        ),
      );
    }

    final automatic = {...receipt, 'Situacao': 'SEPARADO', 'CodUsuario': 81}..remove('CodConferir');

    void cartNotice(String action, String session) {
      final status = action == 'salvar' ? 'SEPARADO' : 'CANCELADA';
      final stage = {...context, 'Situacao': status, 'Item': '00001', 'CodCarrinho': 3};
      (service.stages as _Query<ExpeditionCartRouteInternshipConsultationModel>).row =
          ExpeditionCartRouteInternshipConsultationModel.fromJson(stage);
      events.listeners['separacao.carrinho.$action.listen']!.callback(
        BasicEventModel.create(
          session: session,
          data: {
            'ResponseIn': 'cart',
            'Mutation': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 12,
                'CodCarrinhoPercurso': 6,
                'ItemCarrinhoPercurso': '00001',
                'CodCarrinho': 3,
                'Situacao': status,
              },
            ],
          },
        ),
      );
    }

    for (final action in ['salvar', 'cancelar']) {
      for (final session in ['local', 'desktop']) {
        test('$action $session e aviso F12 concorrente publicam um único fechamento', () async {
          receipts.row = SeparationFinalization.parse(automatic);
          cartNotice(action, session);
          cartNotice(action, session);
          emitSe(automatic);
          emitSe(automatic);
          await Future<void>.delayed(Duration.zero);
          expect(receipts.reads, 2);
          expect(list.single.data!['Mutation'], [documents.row.toJson()]);
          expect(detail.where((e) => e.data!['FinalizationRoute'] == 6), hasLength(1));
          expect(detail.where((e) => (e.data!['Mutation'] as List).isNotEmpty), hasLength(1));
        });
      }
    }

    for (final first in [true, false]) {
      test('F12 antes da leitura do carrinho=$first impede histórico sem recibo', () async {
        if (first) emitSe(automatic);
        final pending = service.finalizations!.afterCart(1, 12, 6);
        if (!first) emitSe(automatic);
        expect(await pending, isFalse);
        expect(list, isEmpty);
        expect(detail, isEmpty);
        receipts.row = SeparationFinalization.parse({...automatic, 'CodUsuario': 99});
        expect(await service.finalizations!.afterCart(1, 12, 6), isFalse);
        expect(list, isEmpty);
        receipts.row = SeparationFinalization.parse(automatic);
        expect(await service.finalizations!.afterCart(1, 12, 6), isTrue);
        expect(list, hasLength(1));
      });
    }

    test('finalização remota suspende edição e preserva publicação e recibo', () async {
      final monitor = service.finalizations!;
      final active = monitor.active;
      active.enableLock((_, _) async => throw StateError('consulta inesperada'), (_, _) {}, (_, _) {});
      active.lock!.connection(true);
      final allowed = active.beginEdit(1, 12);
      expect(allowed(), isTrue);
      receipts.row = SeparationFinalization.parse(automatic);
      emitSe(automatic);
      await Future<void>.delayed(Duration.zero);
      expect(active.lock!.phase(1, 12), CancellationPhase.readOnly);
      expect(allowed(), isFalse);
      expect(list, hasLength(1));
      expect(detail, hasLength(1));
      expect(await monitor.afterCart(1, 12, 6), isTrue);
      expect(active.prepareMutation('separacao.carrinho.cancelar.resolver', {}), isNull);
    });

    test('resposta, eco e F12 concorrentes confirmam a mesma leitura', () async {
      receipts.row = SeparationFinalization.parse(automatic);
      final local = service.finalizations!.afterCart(1, 12, 6);
      emitSe(automatic);
      final echo = service.finalizations!.afterCart(1, 12, 6);
      expect(await Future.wait([local, echo]), [true, true]);
      expect(list, hasLength(1));
      expect(detail, hasLength(1));
    });

    test('aviso de carrinho pode ser relido após falha da consulta do documento', () async {
      routes.row = ExpeditionCartRouteModel.fromJson({...context, 'CodOrigem': 88});
      cartNotice('cancelar', 'desktop');
      await Future<void>.delayed(Duration.zero);
      expect(list, isEmpty);
      routes.row = ExpeditionCartRouteModel.fromJson(context);
      receipts.row = SeparationFinalization.parse(automatic);
      cartNotice('cancelar', 'desktop');
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
    });

    test('queda sem aviso recupera operação do servidor sem atribuir autoria local', () async {
      socket.connectState(false);
      expect(await service.finalizations!.afterCart(1, 12, 6), isFalse);
      expect(receipts.reads, 0);
      receipts.row = SeparationFinalization.parse(automatic);
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list.single.session, isNull);
      expect(detail.single.data!['FinalizationRoute'], 6);
      expect(routes.query!.params.map((p) => p.value), [1, 6]);
      expect(documents.lastQuery!.params.map((p) => p.value), [1, 12]);
      emitSe(automatic);
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
    });

    test('reconexão exige o mesmo recibo descoberto após salvar sem aviso', () async {
      receipts.row = SeparationFinalization.parse(automatic);
      await service.finalizations!.afterCart(1, 12, 6);
      socket.connectState(false);
      receipts.row = SeparationFinalization.parse({...automatic, 'CodUsuario': 98});
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(receipts.reads, 2);
      expect(list, hasLength(1));
    });

    test('queda durante a releitura do carrinho descarta o resultado antigo', () async {
      receipts.row = SeparationFinalization.parse(automatic);
      final pending = service.finalizations!.afterCart(1, 12, 6);
      socket.connectState(false);
      await pending;
      expect(list, isEmpty);
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
      expect(receipts.reads, 2);
    });

    test('mesmo código de usuário em outra empresa invalida a bipagem e a edição anteriores', () async {
      SharedPreferences.setMockInitialValues({});
      final session = UserSessionService();
      final monitor = service.finalizations!;
      final user = FakeUserSessionService.defaultLoggedInAppUser();
      await session.monitorOperator(monitor.setOperator);
      await session.saveUserSession(user);
      final previous = monitor.generation;
      final pending = monitor.active.prepareMutation('separacao.item.insert', {
        'CodEmpresa': 1,
        'CodSepararEstoque': 12,
      })!;
      monitor.active.edit(service, 1, 12);
      final saving = monitor.active.prepareMutation('separacao.carrinho.salvar', {
        'CodEmpresa': 1,
        'CodSepararEstoque': 12,
      })!;
      final changing = session.saveUserSession(
        user.copyWith(userSystemModel: UserSystemModel.fromJson({...user.userSystemModel!.toMap(), 'CodEmpresa': 2})),
      );
      expect(saving, throwsStateError);
      expect(pending, throwsStateError);
      await changing;
      expect(monitor.generation, greaterThan(previous));
      expect(monitor.acceptsCompany(1), isFalse);
      expect(monitor.acceptsCompany(2), isTrue);
      expect(monitor.active.editing, isEmpty);
      expect(pending, throwsStateError);
    });

    test('should resolve only after the operator and sector are confirmed again', () async {
      final access = OperatorAccess();
      final bus = _Socket();
      var calls = 0;
      final monitor = DocumentFinalizationEvents(
        _Events(),
        bus,
        checks,
        routes,
        documents,
        receipts,
        recoverPending: () async {
          calls++;
        },
      );
      monitor.active.access = access;
      monitor.setOperator(1, company: 1, login: 1, sector: 1);
      void confirm(int sector) => access.confirm(1, user: 1, login: 1, sector: sector);
      expect(calls, 0);
      confirm(1);
      expect(calls, 1);
      final check = monitor.active.prepareMutation('separacao.falta.registro.resolver', {
        'CodEmpresa': 1,
        'CodUsuario': 1,
        'CodSetorEstoqueUsuario': 1,
      })!;
      check();
      bus.connectState(false);
      expect(access.permits(1), isFalse);
      bus.connectState(true);
      expect(calls, 1);
      confirm(2);
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
      expect(check, throwsStateError);
      confirm(1);
      expect(calls, 2);
      expect(check, throwsStateError);
      expect(
        monitor.active.prepareMutation('separacao.item.bipar.resolver', {'CodEmpresa': 1, 'CodUsuario': 2}),
        throwsStateError,
      );
    });

    test('troca de setor invalida o contexto e reavalia pendências no mesmo socket', () async {
      SharedPreferences.setMockInitialValues({});
      final sessions = UserSessionService();
      final user = FakeUserSessionService.defaultLoggedInAppUser();
      var calls = 0;
      final monitor = DocumentFinalizationEvents(
        _Events(),
        _Socket(),
        checks,
        routes,
        documents,
        receipts,
        recoverPending: () async {
          calls++;
        },
      );
      await sessions.monitorOperator(monitor.setOperator);
      Future<void> sector(int n) => sessions.saveUserSession(
        user.copyWith(
          userSystemModel: UserSystemModel.fromJson({...user.userSystemModel!.toMap(), 'CodSetorEstoque': n}),
        ),
      );
      await sector(1);
      final allowed = monitor.active.beginEdit(1, 12);
      expect(allowed(), isTrue);
      final pending = sector(2);
      expect(allowed(), isFalse);
      await pending;
      await sector(2);
      expect(calls, 2);
      await sector(1);
      expect(calls, 3);
    });
    test('logout invalida o salvamento antes de remover as preferências', () async {
      SharedPreferences.setMockInitialValues({});
      final session = UserSessionService();
      final monitor = service.finalizations!;
      await session.monitorOperator(monitor.setOperator);
      await session.saveUserSession(FakeUserSessionService.defaultLoggedInAppUser());
      final pending = monitor.active.prepareMutation('separacao.carrinho.salvar', {
        'CodEmpresa': 1,
        'CodSepararEstoque': 12,
      })!;
      final logout = session.clearUserSession();
      expect(pending, throwsStateError);
      expect(monitor.acceptsEvents, isFalse);
      await logout;
    });

    test('reabertura após queda verifica documento mesmo com reserva ativa e libera no próximo aviso', () async {
      final connection = _Socket();
      final events = _Events();
      var locked = false;
      CancellationStatus read() => CancellationStatus.parse({
        'CodEmpresa': 1,
        'CodSepararEstoque': 12,
        'Situacao': 'SEPARANDO',
        'Bloqueado': locked,
        'SegundosRestantes': locked ? 10 : 0,
      });
      final monitor = DocumentFinalizationEvents(
        events,
        connection,
        checks,
        routes,
        documents,
        receipts,
        readCancellation: (_, _) async => read(),
      );
      monitor.start((_, _, _) {});
      addTearDown(monitor.stop);
      final active = monitor.active;
      active.edit(events, 1, 12);
      connection.connectState(false);
      active.remove(events);
      connection.connectState(true);
      await Future<void>.delayed(Duration.zero);
      active.edit(events, 1, 12);
      locked = true;
      final before = documents.reads;
      await active.revalidate!(1, 12);
      expect(documents.reads, before + 1);
      expect(active.needsDocument(1, 12), isFalse);
      expect(active.blocked(1, 12), isTrue);
      locked = false;
      active.lock!.receive(read());
      await Future<void>.delayed(Duration.zero);
      expect(active.blocked(1, 12), isFalse);
    });

    test('erro de documento na reconexão persiste até nova consulta bem-sucedida', () async {
      final active = service.finalizations!.active;
      active.edit(service, 1, 12);
      documents.beforeRead = () => throw StateError('falha');
      socket.connectState(false);
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(active.verificationFailed(1, 12), isTrue);
      expect(active.blocked(1, 12), isTrue);
      documents.beforeRead = null;
      await active.revalidate!(1, 12);
      expect(active.verificationFailed(1, 12), isFalse);
      expect(active.blocked(1, 12), isFalse);
    });

    test('aviso definitivo só é deduplicado após resolver a pendência de carrinho', () async {
      final bus = _Events();
      var reviews = 0;
      final monitor = DocumentFinalizationEvents(
        bus,
        _Socket(),
        checks,
        routes,
        documents,
        receipts,
        recoverCancelled: (company, doc) async {
          expect((company, doc), (1, 12));
          return ++reviews == 3;
        },
        readCancellation: (_, _) async => throw StateError('cancelamento definitivo'),
      );
      monitor.start((_, _, _) {});
      addTearDown(monitor.stop);
      void notifyErp() => bus.listeners['separar.update.listen']!.callback(
        BasicEventModel.create(
          data: {
            'Data': [
              {...documents.row.toJson(), 'Situacao': 'CANCELADA'},
            ],
          },
          eventType: Event.update,
        ),
      );
      void notifyLock() => bus.listeners['separacao.cancelamento.listen']!.callback(
        BasicEventModel.create(
          data: {
            'Data': [
              {
                'CodEmpresa': 1,
                'CodSepararEstoque': 12,
                'Situacao': 'CANCELADA',
                'Bloqueado': false,
                'SegundosRestantes': 0,
              },
            ],
          },
          eventType: Event.update,
        ),
      );
      notifyLock();
      notifyErp();
      notifyErp();
      await Future<void>.delayed(Duration.zero);
      expect(reviews, 2);
      notifyLock();
      await Future<void>.delayed(Duration.zero);
      notifyErp();
      notifyLock();
      expect(reviews, 3);
      expect(monitor.active.cancelled(1, 12), isTrue);
    });

    test('bloqueio remoto e reconexão consultam antes de liberar e preservam cancelamento terminal', () async {
      final bus = _Events();
      final connection = _Socket();
      final row = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 12,
        'Situacao': 'SEPARANDO',
        'Bloqueado': true,
        'SegundosRestantes': 10,
      };
      var response = row;
      var queries = 0;
      var reviews = 0;
      final monitor = DocumentFinalizationEvents(
        bus,
        connection,
        checks,
        routes,
        documents,
        receipts,
        recoverCancelled: (_, _) async {
          reviews++;
          return true;
        },
        readCancellation: (company, id) async {
          queries++;
          return CancellationStatus.parse(response);
        },
      );
      monitor.start((_, _, _) {});
      addTearDown(monitor.stop);
      monitor.active.edit(bus, 1, 12);
      void receive(Map<String, dynamic> status) => bus.listeners['separacao.cancelamento.listen']!.callback(
        BasicEventModel.create(
          data: {
            'Data': [status],
          },
          eventType: Event.insert,
        ),
      );
      receive(row);
      expect(monitor.active.blocked(1, 12), isTrue);
      final free = {...row, 'Bloqueado': false, 'SegundosRestantes': 0};
      receive(free);
      await Future<void>.delayed(Duration.zero);
      expect(queries, 1);
      expect(monitor.active.blocked(1, 12), isTrue);
      connection.connectState(false);
      response = free;
      connection.connectState(true);
      expect(monitor.active.blocked(1, 12), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(queries, 2);
      // A reserva está livre, mas a consulta do documento retornou SEPARADO.
      expect(monitor.active.lock!.phase(1, 12), CancellationPhase.readOnly);
      expect(monitor.active.blocked(1, 12), isTrue);
      connection.connectState(false);
      documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'SEPARANDO'});
      connection.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(queries, 3);
      expect(monitor.active.blocked(1, 12), isFalse);
      receive({...free, 'Situacao': 'CANCELADA'});
      receive({...free, 'Situacao': 'CANCELADA'});
      bus.listeners['separar.update.listen']!.callback(
        BasicEventModel.create(
          data: {
            'Data': [
              {...documents.row.toJson(), 'Situacao': 'CANCELADA'},
            ],
          },
          eventType: Event.update,
        ),
      );
      receive(free);
      expect(reviews, 1);
      expect(monitor.active.cancelled(1, 12), isTrue);
      expect(queries, 3);
    });

    test('cancelamento terminal exige documento e percurso SE exatos na mesma conexão', () async {
      final monitor = service.finalizations!;
      routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'CANCELADA'});
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
      documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'CANCELADA'});
      expect(await monitor.erpCancellation(1, 12, 7), isNull);
      expect(await monitor.erpCancellation(2, 12, 6), isNull);
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
      const valid = documentAudit;
      headers.rows.add(SeparateModel.fromJson(cancelledHeader));
      for (final change in [
        {'ItemOrigem': '00001'},
        {'CodMotivoCancelamento': 0},
        {'CodCancelamento': 5.5},
        {'CodUsuarioCancelamento': 7.1},
        {'CodEmpresa': 1.1},
        {'CodOrigem': 12.1},
        {'CodMotivoCancelamento': 2.5},
        {'DataCancelamento': '2026-02-31'},
        {'DataCancelamento': '31/02/2026'},
        {'HoraCancelamento': null},
        {'Origem': 'CO'},
        {'CodOrigem': 11},
      ]) {
        erpAudit.rows
          ..clear()
          ..add(ExpeditionCancellationModel.fromJson({...valid, ...change}));
        expect(await monitor.erpCancellation(1, 12, 6), isNull);
      }
      erpAudit.rows
        ..clear()
        ..add(ExpeditionCancellationModel.fromJson(valid));
      expect(await monitor.erpCancellation(1, 12, 6), isNotNull);
      headers.rows.clear();
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
      for (final invalid in [
        {'CodEmpresa': 2},
        {'CodSepararEstoque': 13},
        {'Situacao': 'SEPARANDO'},
        {'CodMotivoCancelamento': 3},
        {'CodUsuarioCancelamento': 8},
        {'CodUsuarioCancelamento': 7.5},
        {'DataCancelamento': '2026-12-11'},
        {'DataCancelamento': null},
        {'HoraCancelamento': '12:12:13'},
      ]) {
        headers.rows
          ..clear()
          ..add(SeparateModel.fromJson({...cancelledHeader, ...invalid}));
        expect(await monitor.erpCancellation(1, 12, 6), isNull, reason: 'cabeçalho divergente $invalid');
      }
      headers.rows
        ..clear()
        ..add(SeparateModel.fromJson(cancelledHeader))
        ..add(SeparateModel.fromJson(cancelledHeader));
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
      headers.rows.removeLast();
      erpAudit.rows.add(erpAudit.rows.first);
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
      erpAudit.rows.removeLast();
      documents.beforeRead = () => socket.connectState(false);
      expect(await monitor.erpCancellation(1, 12, 6), isNull);
    });

    test('should prevent ordinary SP and F9 completion when refreshed document is cancelled', () async {
      documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'CANCELADA'});
      await expectLater(service.refreshBalance(1, 12, requireConfirmation: true), throwsStateError);
      expect(service.finalizations!.active.cancelled(1, 12), isTrue);
    });

    for (final cancel in [true, false]) {
      test('ERP exige estágio original e prova da ação aplicada antes de arquivar cancel=$cancel', () async {
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'CANCELADA'});
        documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'CANCELADA'});
        erpAudit.rows.add(ExpeditionCancellationModel.fromJson(documentAudit));
        headers.rows.add(SeparateModel.fromJson(cancelledHeader));
        final stage = {
          ...context,
          'CodCarrinho': 3,
          'Item': '00001',
          'CodUsuarioInicio': 15,
          'HoraInicio': '11:00:00',
          'Situacao': 'CANCELADA',
          'CodUsuarioFinalizacao': 7,
          'DataFinalizacao': '2026-12-12',
          'HoraFinalizacao': '12:00:00',
        };
        final scan = {
          ...stage,
          'ItemCarrinhoPercurso': '00001',
          'Item': '00002',
          'CodProduto': 10,
          'CodSeparador': 7,
          'CodUnidadeMedida': 'UN',
          'Quantidade': '99999999999999.0001',
          'SessionId': 'original',
          'Situacao': 'SP',
        };
        final mark = {...scan, 'Item': '00003', 'Situacao': 'QE'};
        final pending = {
          ...stage,
          'cancel': cancel,
          'ItemCarrinhoPercurso': '00001',
          'VersaoEdicao': 'B' * 64,
          'items': [scan, mark],
        };
        final cp = {
          ...documentAudit,
          'Origem': 'CP',
          'CodOrigem': 6,
          'ItemOrigem': '00001',
          'CodMotivoCancelamento': 1,
          'HoraCancelamento': '12:00:00',
        };
        final stages = _Table(<ExpeditionCartRouteInternshipModel>[]);
        final audit = _Table(<ExpeditionCancellationModel>[]);
        final scans = _Table([SeparationItemModel.fromJson(scan)]);
        var f6 = false;
        final monitor = service.finalizations!;
        final review = PendingCartReview(
          monitor,
          _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson({})),
          _Table(<ExpeditionCartModel>[]),
          scans,
          _Query(SeparateProgressConsultationModel.fromJson({'ProcessoSeparacao': 'N'})),
          audit,
          originalStages: stages,
          recoveryVersion: (_) async => fail('o cadastro atual não comprova o cancelamento do ERP'),
          reopened: (key, user, previous) async =>
              f6 &&
              key == (company: 1, document: 12, route: 6, cart: 3, item: '00001') &&
              user == 7 &&
              previous == 'B' * 64,
        );
        Future<bool> verify(bool applied) =>
            review.cancelledByErp({...pending, 'Aplicada': applied}, confirmed: applied);
        const original = (company: 1, document: 12, route: 6, cart: 3, item: '00001');
        expect(await verify(false), isFalse);
        await expectLater(review.cancelledItemStage(original), throwsStateError);
        for (final invalid in [
          {'CodEmpresa': 2},
          {'CodOrigem': 99},
          {'Origem': 'CO'},
          {'CodCarrinho': 9},
          {'CodCarrinhoPercurso': 8},
          {'Item': '00002'},
          {'CodUsuarioInicio': 4},
          {'CodUsuarioInicio': 0},
          {'HoraInicio': '12:00:01'},
          {'HoraInicio': null},
          {'HoraFinalizacao': '12:12:13'},
          {'DataInicio': '2026-02-31'},
          {'DataFinalizacao': '2026-12-11'},
          {'CodUsuarioFinalizacao': null},
          {'Situacao': 'SEPARADO'},
        ]) {
          stages.rows
            ..clear()
            ..add(ExpeditionCartRouteInternshipModel.fromJson({...stage, ...invalid}));
          expect(await verify(false), isFalse, reason: 'estágio divergente $invalid');
          // O separador da leitura pode ser diferente do autor da abertura.
          if (invalid['CodUsuarioInicio'] != 4) {
            await expectLater(review.cancelledItemStage(original), throwsStateError, reason: 'SP e F9 $invalid');
          }
        }
        stages.rows
          ..clear()
          ..add(ExpeditionCartRouteInternshipModel.fromJson(stage))
          ..add(ExpeditionCartRouteInternshipModel.fromJson(stage));
        expect(await verify(false), isFalse);
        stages.rows.removeLast();
        expect(await review.cancelledByErp(pending, confirmed: false), isFalse, reason: 'sem decisão');
        expect(await verify(false), isTrue, reason: 'UUID selado e SP histórica');
        expect(await review.cancelledItemStage(original), isTrue);
        expect(monitor.active.blocked(1, 12), isTrue);
        expect(await verify(true), isFalse, reason: 'faltou a prova do comando aplicado');
        if (!cancel) {
          f6 = true;
          expect(await verify(true), isTrue);
          expect(await review.cancelledByErp({...pending, 'VersaoEdicao': 'C' * 64}, confirmed: true), isFalse);
          return;
        }
        final cancelledScan = {...scan, 'Situacao': 'CA'};
        scans.rows[0] = SeparationItemModel.fromJson(cancelledScan);
        expect(await verify(true), isFalse, reason: 'auditoria SE não substitui CP');
        for (final change in [
          {'CodUsuarioCancelamento': 8},
          {'HoraCancelamento': '12:12:12'},
          {'ItemOrigem': '00002'},
          {'CodMotivoCancelamento': 2},
        ]) {
          audit.rows
            ..clear()
            ..add(ExpeditionCancellationModel.fromJson({...cp, ...change}));
          expect(await verify(true), isFalse, reason: 'auditoria CP divergente $change');
        }
        audit.rows[0] = ExpeditionCancellationModel.fromJson(cp);
        expect(await verify(true), isTrue, reason: 'CP e foto física comprovadas');
        stages.rows[0] = stages.rows.single.copyWith(horaFinalizacao: '12:12:13');
        audit.rows[0] = audit.rows.single.copyWith(horaCancelamento: '12:12:13');
        expect(await verify(true), isFalse, reason: 'CP posterior ao cancelamento do documento');
        stages.rows[0] = ExpeditionCartRouteInternshipModel.fromJson(stage);
        audit.rows[0] = ExpeditionCancellationModel.fromJson(cp);
        stages.rows[0] = stages.rows.single.copyWith(codUsuarioFinalizacao: 18);
        expect(await verify(true), isFalse, reason: 'outro autor encerrou o estágio');
        stages.rows[0] = ExpeditionCartRouteInternshipModel.fromJson(stage);
        scans.rows.add(SeparationItemModel.fromJson(mark));
        expect(await verify(true), isFalse, reason: 'QE permaneceu');
        scans.rows.removeLast();
        for (final change in [
          {'Situacao': 'SP'},
          {'Situacao': 'FN'},
          {'Quantidade': '99999999999999.0002'},
          {'SessionId': 'outra'},
          {'ItemCarrinhoPercurso': '00002'},
        ]) {
          scans.rows[0] = SeparationItemModel.fromJson({...cancelledScan, ...change});
          expect(await verify(true), isFalse, reason: 'histórico incompatível com o cancelamento $change');
        }
        scans.rows.clear();
        expect(await verify(true), isFalse, reason: 'físico ausente');
      });
    }

    test('restauração espera o perfil confirmado antes de recuperar sem tela e respeita logout', () async {
      SharedPreferences.setMockInitialValues({});
      final user = FakeUserSessionService.defaultLoggedInAppUser();
      await UserSessionService().saveUserSession(user);
      final sessions = UserSessionService();
      final connection = _Socket()..userId = null;
      var count = 0;
      final monitor = DocumentFinalizationEvents(
        _Events(),
        connection,
        checks,
        routes,
        documents,
        receipts,
        recoverPending: () async {
          count++;
        },
      );
      await sessions.monitorOperator(monitor.setOperator);
      expect(count, 0);
      await sessions.saveUserSession(user);
      expect(count, 1);
      await sessions.clearUserSession();
      connection.connectState(false);
      connection.connectState(true);
      expect(count, 1);
      await sessions.saveUserSession(user);
      expect(count, 2);
    });
    test('inicia sem tela, reconecta após fechar a tela e troca operador no mesmo socket', () async {
      final backgroundSocket = _Socket()..userId = null;
      var calls = 0;
      var server = 'one';
      final monitor = DocumentFinalizationEvents(
        _Events(),
        backgroundSocket,
        checks,
        routes,
        documents,
        receipts,
        server: () => server,
        recoverPending: () async {
          calls++;
        },
      );
      monitor.setOperator(null);
      expect(calls, 0);
      monitor.setOperator(1);
      expect(calls, 1);
      monitor.start((_, _, _) {});
      monitor.stop();
      backgroundSocket.connectState(false);
      backgroundSocket.connectState(true);
      expect(calls, 2);
      monitor.active.watch(service, () => [documents.row]);
      final previous = monitor.afterCart(1, 12, 6);
      monitor.setOperator(2);
      expect(await previous, isFalse);
      expect(monitor.active.snapshot(), isEmpty);
      expect(calls, 3);
      monitor.setOperator(2);
      expect(calls, 3);
      monitor.active.accept(SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'CANCELADA'}));
      expect(monitor.active.cancelled(1, 12), isTrue);
      server = 'two';
      backgroundSocket.connectState(true);
      expect(monitor.active.cancelled(1, 12), isFalse);
      expect(calls, 4);
      monitor.setOperator(null);
      backgroundSocket.connectState(false);
      backgroundSocket.connectState(true);
      expect(calls, 4);
    });

    for (final action in ['registro', 'correcao']) {
      test('F9 $action ignora o UUID após reconexão e o aceita para outro operador', () async {
        final callback = events.listeners['separacao.falta.$action.listen']!.callback;
        void notify(String session, String operation) {
          callback(
            BasicEventModel.create(
              session: session,
              data: {
                'ResponseIn': session,
                'Mutation': [
                  {'CodEmpresa': 1, 'CodSepararEstoque': 12, 'Item': '00001', 'Operacao': operation},
                ],
              },
            ),
          );
        }

        final uuid = receipt['Operacao'] as String;
        notify('desktop', uuid);
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(1));
        socket.connectState(false);
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        final before = list.length;
        notify('nova', uuid.toUpperCase());
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(before));
        notify('nova', '3b37ae03-588c-4e79-be98-7de14217b8a5');
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(before + 1));
        socket.userId = 'outro';
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        final changed = list.length;
        notify('nova', uuid);
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(changed + 1));
      });
    }

    test('troca de operador descarta a leitura e aceita o mesmo aviso na nova sessão', () async {
      final monitor = service.finalizations!;
      monitor.setOperator(1);
      receipts.row = SeparationFinalization.parse(automatic);
      cartNotice('salvar', 'local');
      monitor.setOperator(2);
      await Future<void>.delayed(Duration.zero);
      expect(list, isEmpty);
      expect(detail, isEmpty);
      cartNotice('salvar', 'local');
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
    });

    test('recuperação descarta contexto de outro operador', () async {
      socket.connectState(false);
      await service.finalizations!.afterCart(1, 12, 6);
      socket.userId = 'novo';
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(receipts.reads, 0);
      expect(list, isEmpty);
    });

    for (final action in ['salvar', 'cancelar']) {
      test('$action exige V26 mesmo sem aviso de F12', () async {
        cartNotice(action, 'local');
        await Future<void>.delayed(Duration.zero);
        expect(list, isEmpty);
        receipts.row = SeparationFinalization.parse(automatic);
        cartNotice(action, 'local');
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(1));
      });
    }

    for (final cancel in [false, true]) {
      test('F6 após queda exige foto SP e QE íntegra e não desfaz confirmação cancel=$cancel', () async {
        final key = {
          ...automatic,
          'CodCarrinho': 3,
          'ItemCarrinhoPercurso': '00001',
          'CodUsuarioInicio': 5,
          'Ativo': 'S',
          'Situacao': 'SEPARANDO',
        };
        final scan = {
          ...key,
          'Item': '00002',
          'CodProduto': 7,
          'CodUnidadeMedida': 'UN',
          'CodSeparador': 5,
          'Quantidade': '1.0001',
          'SessionId': 'original',
          'Situacao': 'SP',
          'DataSeparacao': '2026-12-12',
        };
        final qe = {...scan, 'Item': '00003', 'Situacao': 'QE'};
        final pending = {
          ...(Map.of(key)..remove('Operacao')),
          'cancel': cancel,
          'items': [scan, qe],
        };
        final stage = {
          ...key,
          'Item': '00001',
          'Origem': 'SE',
          'CodOrigem': 12,
          'DataInicio': '2026-12-12',
          'HoraInicio': '12:00:00',
        };
        final stages = _Query(ExpeditionCartRouteInternshipConsultationModel.fromJson(stage));
        final physical = _Table([
          ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'}),
        ]);
        final scans = _Table([
          SeparationItemModel.fromJson(scan),
          SeparationItemModel.fromJson(qe),
          SeparationItemModel.fromJson({...scan, 'Item': '00004', 'Situacao': 'CA'}),
        ]);
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'EM SEPARACAO'});
        documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'SEPARANDO'});
        final progress = _Query(
          SeparateProgressConsultationModel.fromJson({
            ...key,
            'Origem': 'OB',
            'CodOrigem': documents.row.codOrigem,
            'ProcessoSeparacao': 'S',
          }),
        );
        final review = PendingCartReview(
          service.finalizations!,
          stages,
          physical,
          scans,
          progress,
          _Table(<ExpeditionCancellationModel>[]),
          recoveryVersion: (_) async => 'F' * 64,
          version: (_) async => 'C' * 64,
          reopened: (key, user, previous) async => key.item == '00001' && user == 81 && previous == 'A' * 64,
        );
        Future<bool> verify() => review.check(pending, confirmed: false);
        socket.connectState(false);
        socket.connectState(true);
        expect(await verify(), isTrue);
        expect(await review.check(pending, confirmed: true), isFalse);
        for (final version in ['A' * 64, 'B' * 64]) {
          expect(
            await review.check({...pending, 'VersaoEdicao': version}, confirmed: true),
            !cancel && version == 'A' * 64,
          );
        }
        if (!cancel) {
          final proven = {...pending, 'VersaoEdicao': 'A' * 64};
          final versions = ['A' * 64, 'C' * 64, 'D' * 64, 'E' * 64, 'E' * 64];
          final afterF6 = PendingCartReview(
            service.finalizations!,
            stages,
            physical,
            scans,
            progress,
            _Table(<ExpeditionCancellationModel>[]),
            recoveryVersion: (_) async => 'F' * 64,
            reopened: (_, _, _) async => true,
            version: (_) async => versions.removeAt(0),
          );
          scans.rows[0] = SeparationItemModel.fromJson({...scan, 'Item': '00008'});
          expect(await afterF6.check(proven, confirmed: false), isFalse, reason: 'versão anterior ao F6');
          expect(await afterF6.check(proven, confirmed: true), isFalse, reason: 'novo F8 durante a recuperação');
          expect(await afterF6.check(proven, confirmed: true), isTrue, reason: 'F6 seguido de lote estável');
          expect(versions, isEmpty);
          scans.rows[0] = SeparationItemModel.fromJson({...scan, 'Situacao': 'FN'});
          expect(await review.check(proven, confirmed: true), isFalse, reason: 'F6 deixou FN no estágio aberto');
        }
        for (final change in [
          {'Situacao': 'FN'},
          {'Quantidade': '1.0002'},
          {'SessionId': 'outra'},
        ]) {
          scans.rows[0] = SeparationItemModel.fromJson({...scan, ...change});
          expect(await verify(), isFalse);
        }
        scans.rows[0] = SeparationItemModel.fromJson(scan);
        for (final change in [
          {'NomeUsuarioFinalizacao': 'Anterior'},
          {'Ativo': 'N'},
        ]) {
          stages.row = ExpeditionCartRouteInternshipConsultationModel.fromJson({...stage, ...change});
          expect(await verify(), isFalse);
        }
        stages.row = ExpeditionCartRouteInternshipConsultationModel.fromJson(stage);
        scans.rows.removeAt(1);
        expect(await verify(), isFalse);
        final record = {...pending, 'VersaoEdicao': 'B' * 64};
        var versions = <String>[];
        final proofs = <String>[];
        void Function()? duringVersion;
        void Function()? duringProof;
        final changed = PendingCartReview(
          service.finalizations!,
          stages,
          physical,
          scans,
          progress,
          _Table(<ExpeditionCancellationModel>[]),
          recoveryVersion: (_) async {
            duringProof?.call();
            return proofs.isEmpty ? 'F' * 64 : proofs.removeAt(0);
          },
          version: (_) async {
            duringVersion?.call();
            return versions.isEmpty ? 'C' * 64 : versions.removeAt(0);
          },
          reopened: (_, _, _) async => false,
        );
        Future<bool> resolve() => changed.check(record, confirmed: false);
        expect(await resolve(), isFalse, reason: 'QE removida');
        final blocked = {...record, 'Operacao': receipt['Operacao'], 'Aplicada': false};
        expect(await changed.check(blocked, confirmed: false), isTrue, reason: 'retirada de QE após bloqueio');
        versions = ['B' * 64];
        expect(await changed.check(blocked, confirmed: false), isFalse, reason: 'retirada sem alteração de versão');
        scans.rows.add(SeparationItemModel.fromJson({...qe, 'Quantidade': '2.1234'}));
        expect(await changed.check(blocked, confirmed: false), isFalse, reason: 'QE única sem vínculo');
        scans.rows.last = SeparationItemModel.fromJson({...qe, 'CodSeparador': 999, 'ItemSolicitadoQE': '00020'});
        expect(await changed.check(blocked, confirmed: false), isFalse, reason: 'mesma marca com outro autor');
        scans.rows.last = SeparationItemModel.fromJson({...qe, 'Quantidade': '2.1234', 'ItemSolicitadoQE': '00020'});
        versions = ['C' * 64, 'D' * 64];
        expect(await changed.check(blocked, confirmed: false), isFalse, reason: 'correção concorrente');
        expect(await changed.check(blocked, confirmed: false), isTrue, reason: 'correção estável');
        scans.rows.last = SeparationItemModel.fromJson({...qe, 'ItemSolicitadoQE': '00020'});
        final second = {...qe, 'Item': '00005', 'ItemSolicitadoQE': '00021'};
        scans.rows.add(SeparationItemModel.fromJson(second));
        Future<bool> sealedReview() => changed.check(blocked, confirmed: false);
        proofs.addAll(['F' * 64, 'E' * 64]);
        expect(await sealedReview(), isFalse, reason: 'provas de recuperação divergentes');
        expect(proofs, isEmpty);
        expect(await sealedReview(), isTrue, reason: 'mesmo produto com marcas e demandas distintas');
        expect(await changed.check({...blocked, 'Aplicada': true}, confirmed: true), isFalse);
        for (final invalid in [
          {'Item': '00003'},
          {'ItemSolicitadoQE': null},
          {'ItemSolicitadoQE': '00000'},
          {'ItemSolicitadoQE': '00020'},
        ]) {
          scans.rows.last = SeparationItemModel.fromJson({...second, ...invalid});
          expect(await sealedReview(), isFalse, reason: 'segunda marca inválida $invalid');
        }
        scans.rows.last = SeparationItemModel.fromJson(second);
        duringVersion = () {
          scans.rows.last = SeparationItemModel.fromJson({...second, 'ItemSolicitadoQE': '00022'});
        };
        expect(await sealedReview(), isFalse, reason: 'linha de demanda mudou durante a releitura');
        duringVersion = null;
        scans.rows.removeLast();
        scans.rows.removeLast();
        scans.rows.add(SeparationItemModel.fromJson({...qe, 'ItemSolicitadoQE': '00020'}));
        versions = ['C' * 64, 'D' * 64];
        expect(await resolve(), isFalse, reason: 'F7 e F8 restauraram a foto durante uma nova alteração');
        versions = ['C' * 64, 'C' * 64];
        expect(await resolve(), isTrue, reason: 'mesma foto com revisão V28 estável');
        expect(versions, isEmpty);
        versions = ['B' * 64, 'B' * 64];
        expect(await resolve(), isTrue, reason: 'mesmo estágio e mesma foto estáveis');
        expect(versions, isEmpty);
        expect(await changed.check({...record, 'VersaoEdicao': 'inválida'}, confirmed: false), isFalse);
        scans.rows.removeAt(0);
        expect(await resolve(), isTrue, reason: 'F8 com versão nova estável');
        expect(await changed.check(record, confirmed: true), isFalse);
        versions = ['B' * 64];
        expect(await resolve(), isFalse, reason: 'mesma versão');
        versions = ['C' * 64, 'D' * 64];
        expect(await resolve(), isFalse, reason: 'segunda alteração durante a revisão');
        scans.rows.add(SeparationItemModel.fromJson(scan));
        scans.rows.add(SeparationItemModel.fromJson({...scan, 'Item': '00005'}));
        expect(await resolve(), isTrue, reason: 'F7 adicionou SP');
        scans.rows.add(scans.rows.last);
        expect(await resolve(), isFalse, reason: 'item duplicado');
        scans.rows.removeLast();
        var count = 0;
        duringProof = () {
          if (++count == 2) {
            service.finalizations!.active.accept(
              SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'CANCELADA'}),
            );
          }
        };
        expect(await sealedReview(), isFalse, reason: 'cancelamento ERP durante a última prova');
        expect(count, 2);
        expect(service.finalizations!.active.cancelled(1, 12), isTrue);
      });

      test('pendência cancel=$cancel exige cadastro, estágio, físico, recibo e auditoria aplicável', () async {
        final key = {
          ...automatic,
          'CodCarrinho': 3,
          'ItemCarrinhoPercurso': '00001',
          'CodUsuarioInicio': 5,
          'Ativo': 'S',
        };
        final scan = {
          ...key,
          'Item': '00002',
          'CodProduto': 7,
          'CodUnidadeMedida': 'UN',
          'CodSeparador': 5,
          'Quantidade': '1.0000',
          'Situacao': 'SP',
          'DataSeparacao': '2026-12-12',
        };
        final pending = {
          ...(Map.of(key)..remove('Operacao')),
          'cancel': cancel,
          'items': [scan],
        };
        final stages = _Query(
          ExpeditionCartRouteInternshipConsultationModel.fromJson({
            ...key,
            'Item': '00001',
            'Origem': 'SE',
            'CodOrigem': 12,
            'DataInicio': '2026-12-12',
            'HoraInicio': '12:00:00',
            'Situacao': cancel ? 'CANCELADA' : 'SEPARADO',
            'CodUsuarioFinalizacao': 81,
            'DataFinalizacao': '2026-12-12',
            'HoraFinalizacao': '13:00:00',
          }),
        );
        final physical = _Table([
          ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'}),
        ]);
        final audit = _Table(<ExpeditionCancellationModel>[]);
        final scans = _Table([
          SeparationItemModel.fromJson({...scan, 'Situacao': cancel ? 'CA' : 'FN'}),
        ]);
        final progress = _Query(
          SeparateProgressConsultationModel.fromJson({...key, 'Origem': 'OB', 'ProcessoSeparacao': 'N'}),
        );
        final proofs = <String>[];
        final review = PendingCartReview(
          service.finalizations!,
          stages,
          physical,
          scans,
          progress,
          audit,
          recoveryVersion: (_) async => proofs.isEmpty ? 'F' * 64 : proofs.removeAt(0),
        );
        Future<bool> verify() => review.check(pending, confirmed: false);
        receipts.row = SeparationFinalization.parse(automatic);
        expect(await verify(), isFalse);
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': cancel ? 'LIBERADO' : 'SEPARADO'});
        if (cancel) {
          expect(await verify(), isFalse);
          audit.rows.add(
            ExpeditionCancellationModel.fromJson({
              ...key,
              'CodCancelamento': 2,
              'Origem': 'CP',
              'CodOrigem': 6,
              'ItemOrigem': '00001',
              'CodUsuarioCancelamento': 81,
              'CodMotivoCancelamento': 1,
              'DataCancelamento': '2026-12-12',
              'HoraCancelamento': '13:00:00',
            }),
          );
        }
        expect(await verify(), isTrue);
        final originalStage = stages.row;
        final remote = {
          ...pending,
          'VersaoEdicao': 'A' * 64,
          'items': [
            {...scan, 'SessionId': 'original'},
          ],
        };
        final originalRows = scans.rows.toList();
        final originalAudit = audit.rows.toList();
        final local = {...pending, 'Operacao': receipt['Operacao'], 'VersaoEdicao': 'A' * 64, 'Aplicada': true};
        proofs.addAll(['A' * 64, 'B' * 64]);
        expect(await review.check(local, confirmed: true), isFalse, reason: 'versão mudou após o commit');
        expect(proofs, isEmpty);
        var historyReads = 0;
        stages.beforeRead = () {
          if (++historyReads == 2) stages.row = originalStage.copyWith(codUsuarioFinalizacao: 99);
        };
        expect(await review.check(local, confirmed: true), isFalse, reason: 'estágio mudou entre as leituras');
        expect(historyReads, 2);
        stages.beforeRead = null;
        stages.row = originalStage;
        expect(await review.check(local, confirmed: true), isTrue);
        expect(await review.check({...local, 'Aplicada': false}, confirmed: true), isFalse);
        expect(await review.check({...local, 'Aplicada': null}, confirmed: true), isFalse);
        expect(await review.check(Map.of(local)..remove('VersaoEdicao'), confirmed: true), isFalse);
        if (cancel) {
          final applied = {
            ...remote,
            'items': [scan],
            'Operacao': receipt['Operacao'],
            'Aplicada': true,
          };
          expect(await review.check(applied, confirmed: true), isTrue);
          for (final invalid in [
            originalAudit.single.copyWith(dataCancelamento: DateTime(2026, 12, 11)),
            originalAudit.single.copyWith(horaCancelamento: '13:00:01'),
          ]) {
            audit.rows[0] = invalid;
            expect(await review.check(applied, confirmed: true), isFalse);
          }
          audit.rows[0] = originalAudit.single;
        }
        stages.row = originalStage.copyWith(codUsuarioFinalizacao: 97);
        scans.rows.clear();
        scans.rows.add(
          SeparationItemModel.fromJson({
            ...scan,
            'Item': '00006',
            'SessionId': 'outra',
            'Situacao': cancel ? 'CA' : 'FN',
          }),
        );
        if (cancel) {
          expect(await review.check(remote, confirmed: false), isFalse, reason: 'autor da auditoria diverge');
          audit.rows[0] = audit.rows.single.copyWith(
            codUsuarioCancelamento: 97,
            dataCancelamento: DateTime(2026, 12, 12),
            horaCancelamento: '12:59:59',
          );
          expect(await review.check(remote, confirmed: false), isFalse, reason: 'horário de outra operação');
          audit.rows[0] = audit.rows.single.copyWith(horaCancelamento: '13:00:00');
        }
        expect(await review.check(remote, confirmed: false), isTrue, reason: 'outro operador encerrou após F8 e F7');
        expect(
          await review.check({...remote, 'cancel': !cancel}, confirmed: false),
          isTrue,
          reason: 'encerramento remoto oposto ao pendente',
        );
        final resolved = {...remote, 'Operacao': receipt['Operacao'], 'Aplicada': false};
        stages.row = originalStage;
        if (cancel) audit.rows[0] = audit.rows.single.copyWith(codUsuarioCancelamento: 81);
        expect(await review.check(resolved, confirmed: false), isTrue, reason: 'mesmo operador em outra sessão');
        expect(await review.check({...resolved, 'cancel': !cancel}, confirmed: false), isTrue);
        if (!cancel) {
          final mark = {...scan, 'Item': '00009', 'Situacao': 'QE', 'SessionId': 'qe', 'ItemSolicitadoQE': '00020'};
          final withMark = {
            ...resolved,
            'items': [mark],
          };
          expect(await review.check(withMark, confirmed: false), isTrue, reason: 'retirada antes do fechamento remoto');
          scans.rows.add(SeparationItemModel.fromJson({...mark, 'Quantidade': '2.1234'}));
          expect(await review.check(resolved, confirmed: false), isTrue, reason: 'nova QE remota');
          expect(await review.check(withMark, confirmed: false), isTrue, reason: 'correção de QE remota');
          scans.rows.add(SeparationItemModel.fromJson({...mark, 'Item': '00010'}));
          expect(await review.check(withMark, confirmed: false), isFalse, reason: 'QE duplicada');
          final first = scans.rows.length - 2;
          scans.rows[first] = SeparationItemModel.fromJson({
            ...scans.rows[first].toJson(),
            'ItemSolicitadoQE': '00020',
          });
          for (final target in [null, '00020', '00000', '00021']) {
            scans.rows.last = SeparationItemModel.fromJson({...mark, 'Item': '00010', 'ItemSolicitadoQE': target});
            expect(
              await review.check(withMark, confirmed: false),
              target == '00021',
              reason: 'linha da segunda QE $target',
            );
          }
          scans.rows.removeLast();
          scans.rows.removeLast();
        }
        expect(
          await review.check({...resolved, 'Aplicada': true}, confirmed: true),
          isFalse,
          reason: 'UUID aplicado exige a foto original ou prova F6',
        );
        expect(await review.check({...remote, 'Operacao': receipt['Operacao']}, confirmed: false), isFalse);
        stages.row = originalStage.copyWith(codUsuarioFinalizacao: 97);
        if (cancel) audit.rows[0] = audit.rows.single.copyWith(codUsuarioCancelamento: 97);
        final afterF6 = PendingCartReview(
          service.finalizations!,
          stages,
          physical,
          scans,
          progress,
          audit,
          recoveryVersion: (_) async => 'F' * 64,
          reopened: (_, user, previous) async => user == 81 && previous == 'A' * 64,
        );
        final proven = {...remote, 'cancel': false};
        expect(await afterF6.check(proven, confirmed: true), isTrue, reason: 'F6, lote e encerramento por outro autor');
        expect(await afterF6.check({...remote, 'cancel': true}, confirmed: true), isFalse);
        final stageBefore = stages.row;
        var readCount = 0;
        stages.beforeRead = () {
          if (++readCount == 2) stages.row = stageBefore.copyWith(codUsuarioFinalizacao: 98);
        };
        expect(await review.check(remote, confirmed: false), isFalse, reason: 'encerramento mudou entre consultas');
        stages.beforeRead = null;
        stages.row = stageBefore;
        expect(await review.check(remote, confirmed: true), isFalse, reason: 'não substituir recibo local');
        expect(await review.check(pending, confirmed: false), isFalse, reason: 'sem versão anterior');
        scans.rows.add(SeparationItemModel.fromJson({...scan, 'Item': '00007', 'Situacao': 'SP'}));
        expect(await review.check(remote, confirmed: false), isFalse, reason: 'SP remanescente');
        expect(await afterF6.check(proven, confirmed: true), isFalse, reason: 'F6 não valida estágio final com SP');
        scans.rows
          ..clear()
          ..addAll(originalRows);
        audit.rows
          ..clear()
          ..addAll(originalAudit);
        stages.row = originalStage;
        for (final badTime in ['25:00:00', '11:59:59', 'invalida']) {
          stages.row = originalStage.copyWith(horaFinalizacao: badTime);
          expect(await verify(), isFalse, reason: 'encerramento inválido sem reutilização $badTime');
        }
        stages.row = originalStage;
        final next = ExpeditionCartRouteInternshipConsultationModel.fromJson({
          ...key,
          'CodCarrinhoPercurso': 2,
          'CodOrigem': 19,
          'Origem': 'SE',
          'Item': '00001',
          'CodUsuarioInicio': 25,
          'DataInicio': '2026-12-12',
          'HoraInicio': '13:00:01',
          'Situacao': 'SEPARANDO',
        });
        stages.extra.add(next);
        expect(await verify(), isFalse, reason: 'cadastro incompatível com o novo uso');
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'});
        expect(await verify(), isTrue, reason: 'novo uso posterior ao encerramento');
        final beforeGrouping = scans.rows.single;
        scans.rows[0] = beforeGrouping.copyWith(sessionId: 'original');
        final grouped = {
          ...next.toJson(),
          'DataFinalizacao': '2026-12-12',
          'HoraFinalizacao': '13:00:02',
          'CodUsuarioFinalizacao': 25,
          'Ativo': 'S',
          'Origem': 'CO',
          'Situacao': 'AGRUPADO',
          'CarrinhoAgrupador': 'N',
          'VinculoCOValido': 'S',
        };
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'LIBERADO'});
        for (final target in [null, 3, 0, -1, 8.5, '8', 8]) {
          stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson({
            ...grouped,
            'CodCarrinhoAgrupador': target,
          });
          expect(
            await review.check({
              ...resolved,
              'items': [scan],
            }, confirmed: false),
            target == 8,
            reason: 'destino do agrupamento $target',
          );
        }
        Future<bool> checkCO() => review.check({
          ...resolved,
          'items': [scan],
        }, confirmed: false);
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Ativo': 'N', 'Situacao': 'LIBERADO'});
        expect(await checkCO(), isFalse, reason: 'cadastro inativo após agrupamento');
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'});
        expect(await verify(), isFalse, reason: 'agrupamento sem liberação');
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'LIBERADO'});
        for (final invalid in [
          {'CarrinhoAgrupador': 'S'},
          {'VinculoCOValido': 'N'},
          {'VinculoCOValido': null},
        ]) {
          stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson({
            ...grouped,
            'CodCarrinhoAgrupador': 8,
            ...invalid,
          });
          expect(await checkCO(), isFalse, reason: 'agrupamento inconsistente $invalid');
        }
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'CONFERIDO'});
        final undone = {...grouped, 'Situacao': 'CONFERIDO'};
        for (final proof in ['N', null, 'S']) {
          stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson({
            ...undone,
            'VinculoCOValido': proof,
          });
          expect(await checkCO(), proof == 'S', reason: 'desagrupamento exige prova do servidor');
        }
        for (final target in [8, 'inválido', 0, 8.5]) {
          stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson({
            ...undone,
            'CodCarrinhoAgrupador': target,
          });
          expect(await checkCO(), isFalse, reason: 'vínculo residual ou inválido $target');
        }
        stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson(undone);
        var groupingReads = 0;
        stages.beforeRead = () {
          if (++groupingReads == 2) {
            stages.extra[0] = ExpeditionCartRouteInternshipConsultationModel.fromJson({
              ...undone,
              'CarrinhoAgrupador': 'S',
            });
          }
        };
        expect(await checkCO(), isFalse, reason: 'destino mudou durante a revisão');
        stages.beforeRead = null;
        expect(await checkCO(), isTrue, reason: 'destino estável e validado');
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'});
        stages.extra[0] = next;
        scans.rows[0] = beforeGrouping;
        final originalScan = scans.rows.single;
        final exact = {...scan, 'Quantidade': '99999999999999.9999', 'SessionId': 'leitura'};
        final persisted = {
          ...pending,
          'items': [exact],
        };
        for (final confirmed in [true, false]) {
          for (final change in <Map<String, dynamic>>[
            {},
            {'Quantidade': '99999999999999.9998'},
            {'SessionId': 'outra'},
            {'CodSeparador': 9},
            {'CodUnidadeMedida': 'CX'},
            {'CodProduto': 55},
            {'Item': '00003'},
          ]) {
            scans.rows[0] = SeparationItemModel.fromJson({...exact, 'Situacao': cancel ? 'CA' : 'FN', ...change});
            expect(
              await review.check(persisted, confirmed: confirmed),
              change.isEmpty,
              reason: 'confirmado=$confirmed $change',
            );
          }
        }
        scans.rows[0] = originalScan;
        stages.extra[0] = next.copyWith(
          situacao: ExpeditionSituation.separado,
          dataFinalizacao: next.dataInicio,
          horaFinalizacao: '14:00:00',
          codUsuarioFinalizacao: 25,
        );
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'SEPARADO'});
        expect(await verify(), isFalse, reason: 'progresso de outro documento');
        for (final origin in ['OB', 'CP']) {
          for (final status in ['SEPARANDO', 'SEPARADO', 'SEPARADO PARCIAL', 'PENDENCIA ESTOQUE']) {
            progress.byDocument[19] = SeparateProgressConsultationModel.fromJson({
              ...key,
              'CodSepararEstoque': 19,
              'Origem': origin,
              'CodOrigem': 45,
              'Situacao': status,
              'ProcessoSeparacao': status == 'SEPARADO' ? 'N' : 'S',
            });
            final released = origin == 'CP' && status.startsWith('SEPARADO');
            for (final registration in ['LIBERADO', 'SEPARADO']) {
              physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': registration});
              expect(await verify(), released == (registration == 'LIBERADO'), reason: '$origin $status $registration');
            }
          }
        }
        physical.rows[0] = ExpeditionCartModel.fromJson({...key, 'Situacao': 'EM SEPARACAO'});
        for (final time in ['12:30:00', '13:00:00', '25:00:00']) {
          stages.extra[0] = next.copyWith(horaInicio: time);
          expect(await verify(), isFalse, reason: 'uso inválido ou simultâneo $time');
        }
        stages.extra[0] = next;
        if (cancel) {
          final original = audit.rows.removeLast();
          expect(await verify(), isFalse);
          audit.rows.add(original);
        }
        receipts.row = null;
        expect(await verify(), isFalse);
        receipts.row = SeparationFinalization.parse(automatic);
        scans.rows.clear();
        expect(await verify(), isFalse);
      });
    }

    for (final status in ['SEPARADO', 'SEPARADO PARCIAL']) {
      test('CP $status exige LIBERADO inclusive quando o físico está em outro estágio', () {
        final state = SeparateProgressConsultationModel.fromJson({
          ...automatic,
          'Origem': 'CP',
          'Situacao': status,
          'ProcessoSeparacao': 'S',
        });
        expect(savedRegistration(ExpeditionCartSituation.liberado, state), isTrue);
        expect(savedRegistration(ExpeditionCartSituation.separado, state), isFalse);
      });
    }
    for (final other in ['CANCELADA', 'SEPARADO', 'DESCONHECIDA']) {
      test('reconexão com segundo percurso $other exige um único não cancelado', () async {
        routes.history.add(
          ExpeditionCartRouteModel.fromJson({...context, 'CodCarrinhoPercurso': 90, 'Situacao': other}),
        );
        service.finalizations!.active.watch(service, () => [documents.row]);
        socket.connectState(false);
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(other == 'CANCELADA' ? 1 : 0));
      });
    }

    test('ERP cancela somente a chave de Data sem Session, ignorando Mutation de carrinho', () {
      final active = service.finalizations!.active;
      final row = {...documents.row.toJson(), 'Situacao': 'CANCELADA'};
      final listener = events.listeners['separar.update.listen']!;
      listener.callback(
        BasicEventModel.create(
          data: {
            'Mutation': [row],
          },
          eventType: Event.update,
        ),
      );
      expect(active.cancelled(1, 12), isFalse);
      listener.callback(
        BasicEventModel.create(
          data: {
            'Data': [{}, row, row],
          },
          eventType: Event.update,
        ),
      );
      expect(active.cancelled(1, 12), isTrue);
      expect(active.cancelled(2, 12), isFalse);
      expect(active.cancelled(1, 13), isFalse);
      expect(active.current(documents.row).situacao.code, 'CANCELADA');
    });

    for (final editing in [true, false]) {
      test('reconexão recupera cancelamento ERP sem percurso ativo, edição $editing', () async {
        final active = service.finalizations!.active;
        final original = documents.row;
        active.watch(service, () => [original]);
        if (editing) active.edit(service, 1, 12);
        socket.connectState(false);
        expect(active.blocked(1, 12), editing);
        documents.row = SeparateConsultationModel.fromJson({...original.toJson(), 'Situacao': 'CANCELADA'});
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'CANCELADA'});
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(active.cancelled(1, 12), isTrue);
        expect(list, isEmpty);
      });
    }

    test('releitura divergente mantém bloqueio até consulta exata sem inferir cancelamento pelo percurso', () async {
      final active = service.finalizations!.active;
      active.edit(service, 1, 12);
      socket.connectState(false);
      final original = documents.row;
      documents.row = SeparateConsultationModel.fromJson({
        ...original.toJson(),
        'CodEmpresa': 2,
        'Situacao': 'CANCELADA',
      });
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(active.blocked(1, 12), isTrue);
      expect(active.cancelled(1, 12), isFalse);
      documents.row = original;
      await active.revalidate!(1, 12);
      expect(active.blocked(1, 12), isFalse);
    });

    test('reconecta documento ativo sem aviso fora dos 16 recentes e exige V26', () async {
      final monitor = service.finalizations!;
      final open = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'SEPARANDO'});
      monitor.active.watch(service, () => [open]);
      socket.connectState(false);
      for (var i = 20; i < 38; i++) {
        await monitor.afterCart(1, i, i);
      }
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list, isEmpty);
      receipts.row = SeparationFinalization.parse(automatic);
      socket.connectState(false);
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
      monitor.active.remove(service);
      expect(monitor.active.snapshot(), isEmpty);
    });

    test('sem recibo preserva histórico coerente e rejeita fechamento parcial', () async {
      final monitor = service.finalizations!;
      monitor.active.watch(service, () => [documents.row]);
      socket.connectState(false);
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list.single.session, isNull);
      routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'EM SEPARACAO'});
      await monitor.afterCart(1, 12, 6);
      expect(list, hasLength(1));
      documents.row = SeparateConsultationModel.fromJson({...documents.row.toJson(), 'Situacao': 'SEPARANDO'});
      await monitor.afterCart(1, 12, 6);
      expect(list, hasLength(2));
    });

    test('não publica documento com recibo de outro percurso ou situação', () async {
      for (final field in [
        {'CodCarrinhoPercurso': 9},
        {'Situacao': 'PENDENCIA ESTOQUE'},
      ]) {
        receipts.row = SeparationFinalization.parse({...automatic, ...field});
        await service.finalizations!.afterCart(1, 12, 6);
      }
      expect(list, isEmpty);
      expect(detail, isEmpty);
    });

    for (final status in SeparationFinalization.statuses) {
      test('SE $status valida recibo, ignora repetição e relê na reconexão', () async {
        final row = {...receipt, 'Situacao': status}..remove('CodConferir');
        receipts.row = SeparationFinalization.parse(row);
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': status});
        documents.row = SeparateConsultationModel.fromJson({...row, 'Origem': 'OB', 'DataEmissao': '2026-12-12'});
        emitSe(row);
        emitSe(row);
        await Future<void>.delayed(Duration.zero);
        expect(receipts.reads, 1);
        expect(checks.reads, 0);
        expect(list.single.data!['Mutation'], [documents.row.toJson()]);
        expect(detail.single.data!['FinalizationRoute'], 6);
        socket.connectState(false);
        if (status != 'PENDENCIA ESTOQUE') routes.row = ExpeditionCartRouteModel.fromJson(context);
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(2));
      });
    }
    for (final (origin, status, path, valid) in [
      ('OB', 'SEPARADO PARCIAL', 'EM PAUSA', true),
      ('CP', 'SEPARADO', 'SEPARADO', true),
      ('CP', 'SEPARADO', 'CONFERIDO', false),
      ('OB', 'PENDENCIA ESTOQUE', 'EM CONFERENCIA', false),
      ('CP', 'PENDENCIA ESTOQUE', 'FINALIZADA', false),
      ('SE', 'SEPARADO', 'SEPARADO', false),
    ]) {
      test('reconcilia $origin $status com percurso $path', () async {
        final row = {...receipt, 'Situacao': status}..remove('CodConferir');
        receipts.row = SeparationFinalization.parse(row);
        routes.row = ExpeditionCartRouteModel.fromJson({
          ...context,
          'Situacao': path,
          'DataFinalizacao': '2026-12-12',
          'HoraFinalizacao': '12:00:00',
        });
        documents.row = SeparateConsultationModel.fromJson({...row, 'Origem': origin, 'DataEmissao': '2026-12-12'});
        emitSe(row);
        await Future<void>.delayed(Duration.zero);
        expect(list.length, valid ? 1 : 0);
        expect(detail.length, valid ? 1 : 0);
      });
    }
    test('aviso atrasado durante uma leitura válida não descarta a confirmação atual', () async {
      final row = {...receipt, 'Situacao': 'SEPARADO'}..remove('CodConferir');
      receipts.row = SeparationFinalization.parse(row);
      emitSe(row);
      emitSe({...row, 'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a6'});
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
      expect(detail, hasLength(1));
    });
    test('SE ignora evento antigo, incompleto, sem recibo ou de percurso divergente', () async {
      final row = {...receipt, 'Situacao': 'SEPARADO'}..remove('CodConferir');
      emitSe({...row, 'CodUsuario': 0});
      emitSe({...row, 'Extra': 1});
      expect(receipts.reads, 0);
      emitSe(row);
      await Future<void>.delayed(Duration.zero);
      receipts.row = SeparationFinalization.parse({...row, 'CodUsuario': 99});
      emitSe(row);
      await Future<void>.delayed(Duration.zero);
      receipts.row = SeparationFinalization.parse(row);
      routes.row = ExpeditionCartRouteModel.fromJson({...context, 'CodOrigem': 88});
      emitSe(row);
      await Future<void>.delayed(Duration.zero);
      expect(receipts.reads, 3);
      expect(list, isEmpty);
      expect(detail, isEmpty);
    });
    test('consulta o par exato uma vez e preserva a situação da separação sem inventar estágio', () async {
      emit();
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(checks.reads, 1);
      expect({for (final p in checks.lastQuery!.params) p.key: p.value}, {'CodEmpresa': 1, 'CodConferir': 20});
      expect({for (final p in routes.query!.params) p.key: p.value}, {'CodEmpresa': 1, 'CodCarrinhoPercurso': 6});
      expect({for (final p in documents.lastQuery!.params) p.key: p.value}, {'CodEmpresa': 1, 'CodSepararEstoque': 12});
      expect(list.single.data!['Mutation'], [documents.row.toJson()]);
      expect(detail.single.data, {'FinalizationRoute': 6, 'Separation': documents.row.toJson(), 'Mutation': []});
    });
    test('rejeita recibos inválidos antes de consultar', () async {
      emit({'CodUsuario': 0});
      emit({'CodSepararEstoque': '12'});
      emit({'Operacao': 'abc'});
      emit({'Situacao': 'EM CONFERENCIA'});
      emit({'Itens': []});
      expect(checks.reads, 0);
    });
    test('não publica par parcial ou vínculo errado e permite novo aviso após falha', () async {
      for (final changes in [
        {'Situacao': 'EM CONFERENCIA'},
        {'Origem': 'CO'},
        {'CodOrigem': 20},
        {'CodCarrinhoPercurso': 7},
      ]) {
        routes.row = ExpeditionCartRouteModel.fromJson({...context, ...changes});
        emit();
        await Future<void>.delayed(Duration.zero);
      }
      expect(documents.reads, 0);
      routes.row = ExpeditionCartRouteModel.fromJson(context);
      checks.row = checks.row.copyWith(codCarrinhoPercurso: 9);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(list, isEmpty);
      checks.row = checks.row.copyWith(codCarrinhoPercurso: 6);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
    });
    for (final status in [
      'CONFERIDO',
      'EM EMBALAGEM',
      'EMBALANDO',
      'EMBALADO',
      'EM ENTREGA',
      'ENTREGUE',
      'FINALIZADA',
    ]) {
      test('aceita percurso $status com conferência concluída no aviso e na recuperação', () async {
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': status});
        emit();
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(1));
        socket.connectState(false);
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(detail, hasLength(2));
        expect(documents.reads, 2);
        checks.row = ExpeditionCheckConsultationModel.fromJson({...context, 'Situacao': 'EM CONFERENCIA'});
        socket.connectState(false);
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(checks.reads, 3);
        expect(documents.reads, 2);
        expect(list, hasLength(2));
      });
    }
    test('após queda ignora percurso incompatível e recupera avanço até a entrega', () async {
      emit();
      socket.connectState(false);
      await Future<void>.delayed(Duration.zero);
      for (final status in ['EM PAUSA', 'CANCELADA', 'DESCONHECIDO', 'SEPARADO', 'ENTREGUE']) {
        routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': status});
        socket.connectState(true);
        await Future<void>.delayed(Duration.zero);
        expect(list, hasLength(status == 'ENTREGUE' ? 1 : 0));
        socket.connectState(false);
      }
      expect(documents.reads, 1);
    });
    test('descarta leitura interrompida e revalida ambos abertos na reconexão e ao voltar', () async {
      emit();
      socket.connectState(false);
      await Future<void>.delayed(Duration.zero);
      expect(list, isEmpty);
      checks.row = ExpeditionCheckConsultationModel.fromJson({...context, 'Situacao': 'EM ANDAMENTO'});
      routes.row = ExpeditionCartRouteModel.fromJson({...context, 'Situacao': 'EM CONFERENCIA'});
      socket.connectState(true);
      await Future<void>.delayed(Duration.zero);
      expect(list, hasLength(1));
      service.remove('list');
      service.remove('detail');
      expect(socket.callback, isNull);
      expect(events.listeners, isEmpty);
      routes.row = ExpeditionCartRouteModel.fromJson(context);
      subscribe();
      await Future<void>.delayed(Duration.zero);
      expect(checks.reads, 3);
      expect(list, hasLength(1));
      expect(detail, hasLength(1));
    });
  });
  _conferenceTests(cancellation: false);
  _conferenceTests(cancellation: true);
  for (final (action, status) in [
    ('abrir', 'SEPARANDO'),
    ('recuperar', 'SEPARANDO'),
    ('recuperar.itens', 'SEPARANDO'),
    ('separarTudo', 'SEPARANDO'),
    ('reconferirTudo', 'SEPARANDO'),
    ('reabrir', 'SEPARANDO'),
    ('salvar', 'SEPARADO'),
    ('cancelar', 'CANCELADA'),
  ]) {
    test('$action outra sessão atualiza estágio e documento uma vez por recibo', () async {
      final recovery = action.startsWith('recuperar');
      final bulk = recovery || action == 'separarTudo' || action == 'reconferirTudo';
      final count = recovery
          ? 'ItensRecuperados'
          : action == 'separarTudo'
          ? 'ItensAdicionados'
          : 'ItensRemovidos';
      final receipt = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 20,
        'CodCarrinho': 5,
        'CodCarrinhoPercurso': 6,
        'ItemCarrinhoPercurso': '00001',
        if (action == 'salvar' || action == 'cancelar') ...{
          'CodUsuario': 7,
          'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
        },
        if (bulk) ...{
          if (recovery) ...{
            'CodSepararEstoqueOrigem': 19,
            'CodCarrinhoPercursoOrigem': 4,
            'ItemCarrinhoPercursoOrigem': '00002',
            'Situacao': status,
          } else
            'CodUsuario': 7,
          'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
          count: 519,
        } else
          'Situacao': status,
      };
      final events = _Events();
      final stages = _Query(
        ExpeditionCartRouteInternshipConsultationModel.fromJson({
          ...receipt,
          'Situacao': status,
          'Origem': 'SE',
          'CodOrigem': 20,
          'Item': '00001',
          'CodUsuarioInicio': 5,
          'Ativo': 'S',
          'HoraInicio': '09:00:00',
          'DataInicio': '2026-12-12',
        }),
      );
      final documents = _Query(
        SeparateConsultationModel.fromJson({...receipt, 'Situacao': 'SEPARANDO', 'DataEmissao': '2026-12-12'}),
      );
      final reviewed = <String>[];
      final service = CartCancellationEvents(
        events,
        stages,
        documents,
        recoverDocument: (company, document) async => reviewed.add('$company/$document'),
      );
      final updates = <String>[];
      for (final cart in [true, false]) {
        service.add(
          EventListenerModel(
            id: cart.toString(),
            event: Event.update,
            callback: (event) {
              if (cart && bulk) {
                final target = event.data!['BulkSeparation'] as Map;
                updates.add(
                  "${target['CodEmpresa']}/${target['CodSepararEstoque']}/${target['CodCarrinhoPercurso']}/${target['ItemCarrinhoPercurso']}/${target['CodCarrinho']}",
                );
                return;
              }
              updates.add(event.data!['Mutation'].single['Situacao'] as String);
            },
          ),
          cart: cart,
        );
      }
      expect(events.subscriptions, 17);
      final remote = BasicEventModel.create(
        session: 'other',
        data: {
          'ResponseIn': 'uuid',
          'Mutation': [receipt],
        },
      );
      final notify = events.listeners['separacao.carrinho.$action.listen']!.callback;
      if (action == 'reabrir') {
        for (final extra in [
          {'Error': '50092'},
          {
            'Mutation': [
              {...receipt, 'Itens': []},
            ],
          },
        ]) {
          notify(BasicEventModel.create(session: 'desktop', data: {...remote.data!, ...extra}));
        }
        expect(stages.reads, 0);
        final original = stages.row;
        stages.row = original.copyWith(horaFinalizacao: '10:00:00');
        notify(remote);
        await Future<void>.delayed(Duration.zero);
        expect(updates, isEmpty);
        stages.row = original;
        final openDocument = documents.row;
        documents.row = SeparateConsultationModel.fromJson({...openDocument.toJson(), 'Situacao': 'SEPARADO'});
        notify(remote);
        await Future<void>.delayed(Duration.zero);
        expect(updates, isEmpty);
        documents.row = openDocument;
        expect(stages.lastQuery!.shouldFetchAllPages, isTrue);
      }
      reviewed.clear();
      final beforeStages = stages.reads;
      final beforeDocuments = documents.reads;
      if (bulk || action == 'salvar' || action == 'cancelar') {
        for (final changes in [
          {'Operacao': 'abc'},
          {count: 0},
          {count: 1.5},
          {'VersaoEdicao': 'A' * 64},
          if (recovery) ...[
            {'CodSepararEstoqueOrigem': 0},
            {'ItemCarrinhoPercursoOrigem': '00000'},
            {'Situacao': 'CANCELADA'},
          ] else if (bulk)
            {'Situacao': status},
          {'Itens': []},
          {'CodUsuario': 0},
        ]) {
          notify(
            BasicEventModel.create(
              session: 'other',
              data: {
                'ResponseIn': 'bad',
                'Mutation': [
                  {...receipt, ...changes},
                ],
              },
            ),
          );
        }
        expect(stages.reads, 0);
        expect(documents.reads, 0);
      }
      notify(remote);
      notify(
        receipt.containsKey('Operacao')
            ? BasicEventModel.create(
                session: 'other',
                data: {
                  'ResponseIn': 'duplicate',
                  'Mutation': [
                    {...receipt, 'Operacao': receipt['Operacao'].toString().toUpperCase()},
                  ],
                },
              )
            : remote,
      );
      await Future<void>.delayed(Duration.zero);
      expect(updates, unorderedEquals([bulk ? '1/20/6/00001/5' : status, 'SEPARANDO']));
      expect(reviewed, action == 'abrir' ? isEmpty : equals(['1/20']));
      expect(stages.reads, beforeStages + (bulk ? 0 : 1));
      expect(documents.reads, beforeDocuments + 1);
      service.remove('true');
      expect(events.listeners, isNotEmpty);
      service.remove('false');
      expect(events.listeners, isEmpty);
    });
  }
}
