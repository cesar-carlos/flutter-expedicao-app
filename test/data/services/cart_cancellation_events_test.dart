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

class _Routes extends Fake implements BasicRepository<ExpeditionCartRouteModel> {
  late ExpeditionCartRouteModel row;
  QueryBuilder? query;
  @override
  Future<List<ExpeditionCartRouteModel>> select(QueryBuilder queryBuilder) async {
    query = queryBuilder;
    return [row];
  }
}

class _Events extends Fake implements EventService {
  final listeners = <String, EventListenerModel>{};
  int subscriptions = 0;
  @override
  void subscribe(String eventName, EventListenerModel listener) {
    expect(listener.allEvent, isFalse);
    listeners[eventName] = listener;
    subscriptions++;
  }

  @override
  void unsubscribe(String listenerId) {
    listeners.removeWhere((_, l) => l.id == listenerId);
  }
}

class _Query<T> implements BasicConsultationRepository<T> {
  T row;
  QueryBuilder? lastQuery;
  int reads = 0;
  _Query(this.row);
  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async {
    reads++;
    lastQuery = queryBuilder;
    return [row];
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
        finalizations: DocumentFinalizationEvents(events, socket, checks, routes, documents, receipts = _Receipts()),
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
    ('separarTudo', 'SEPARANDO'),
    ('reabrir', 'SEPARANDO'),
    ('salvar', 'SEPARADO'),
    ('cancelar', 'CANCELADA'),
  ]) {
    test('$action outra sessão atualiza estágio e documento uma vez por recibo', () async {
      final receipt = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 20,
        'CodCarrinho': 5,
        'CodCarrinhoPercurso': 6,
        'ItemCarrinhoPercurso': '00001',
        if (action == 'separarTudo') ...{
          'CodUsuario': 7,
          'Operacao': '1b37ae03-588c-4e79-be98-7de14217b8a5',
          'ItensAdicionados': 519,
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
          'DataInicio': '2026-12-12',
        }),
      );
      final documents = _Query(
        SeparateConsultationModel.fromJson({...receipt, 'Situacao': 'SEPARANDO', 'DataEmissao': '2026-12-12'}),
      );
      final service = CartCancellationEvents(events, stages, documents);
      final updates = <String>[];
      for (final cart in [true, false]) {
        service.add(
          EventListenerModel(
            id: cart.toString(),
            event: Event.update,
            callback: (event) {
              updates.add(event.data!['Mutation'].single['Situacao'] as String);
            },
          ),
          cart: cart,
        );
      }
      expect(events.subscriptions, 7);
      final remote = BasicEventModel.create(
        session: 'other',
        data: {
          'ResponseIn': 'uuid',
          'Mutation': [receipt],
        },
      );
      final notify = events.listeners['separacao.carrinho.$action.listen']!.callback;
      if (action == 'separarTudo') {
        for (final changes in [
          {'Operacao': 'abc'},
          {'ItensAdicionados': 0},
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
        action == 'separarTudo'
            ? BasicEventModel.create(
                session: 'other',
                data: {
                  'ResponseIn': 'duplicate',
                  'Mutation': [receipt],
                },
              )
            : remote,
      );
      await Future<void>.delayed(Duration.zero);
      expect(updates, unorderedEquals([status, 'SEPARANDO']));
      expect(stages.reads, 1);
      expect(documents.reads, 1);
      service.remove('true');
      expect(events.listeners, isNotEmpty);
      service.remove('false');
      expect(events.listeners, isEmpty);
    });
  }
}
