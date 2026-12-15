import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/data/services/cart_cancellation_events.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';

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

void main() {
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
