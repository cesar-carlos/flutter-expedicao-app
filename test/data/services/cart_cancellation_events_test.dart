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
  final T row;
  int reads = 0;
  _Query(this.row);
  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async {
    reads++;
    return [row];
  }
}

void main() {
  for (final (action, status) in [
    ('abrir', 'SEPARANDO'),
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
        'Situacao': status,
      };
      final events = _Events();
      final stages = _Query(
        ExpeditionCartRouteInternshipConsultationModel.fromJson({
          ...receipt,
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
      expect(events.subscriptions, 4);
      final remote = BasicEventModel.create(
        session: 'other',
        data: {
          'ResponseIn': 'uuid',
          'Mutation': [receipt],
        },
      );
      events.listeners['separacao.carrinho.$action.listen']!.callback(remote);
      events.listeners['separacao.carrinho.$action.listen']!.callback(remote);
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
