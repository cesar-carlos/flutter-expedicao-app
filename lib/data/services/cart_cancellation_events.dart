import 'dart:async';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';

class CartCancellationEvents {
  static const _id = 'exp-cart-cancellation';
  final EventService events;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicConsultationRepository<SeparateConsultationModel> documents;
  final _seen = <String>{};
  final _listeners = <String, ({bool cart, EventCallback callback})>{};
  CartCancellationEvents(this.events, this.stages, this.documents);

  void add(EventListenerModel listener, {required bool cart}) {
    if (_listeners.isEmpty) {
      for (final (action, status) in [
        ('abrir', ExpeditionSituation.separando),
        ('reabrir', ExpeditionSituation.separando),
        ('cancelar', ExpeditionSituation.cancelada),
        ('salvar', ExpeditionSituation.separado),
      ]) {
        events.subscribe(
          'separacao.carrinho.$action.listen',
          EventListenerModel(
            id: '$_id-$action',
            event: Event.update,
            callback: (event) => unawaited(_handle(event, status)),
          ),
        );
      }
    }
    _listeners[listener.id] = (cart: cart, callback: listener.callback);
  }

  void remove(String id) {
    if (_listeners.remove(id) != null && _listeners.isEmpty) {
      events.unsubscribe('$_id-abrir');
      events.unsubscribe('$_id-reabrir');
      events.unsubscribe('$_id-cancelar');
      events.unsubscribe('$_id-salvar');
    }
  }

  Future<void> _handle(BasicEventModel event, ExpeditionSituation status) async {
    final rows = event.data?['Mutation'];
    final response = event.data?['ResponseIn'];
    if (rows is! List || rows.length != 1 || rows.single is! Map || response is! String || response.isEmpty) return;
    final row = rows.single as Map;
    final company = row['CodEmpresa'],
        document = row['CodSepararEstoque'],
        route = row['CodCarrinhoPercurso'],
        stage = row['ItemCarrinhoPercurso'],
        cart = row['CodCarrinho'];
    if (row['Situacao'] != status.code ||
        company is! int ||
        company <= 0 ||
        document is! int ||
        document <= 0 ||
        route is! int ||
        route <= 0 ||
        stage is! String ||
        stage == '00000' ||
        !RegExp(r'^\d{5}$').hasMatch(stage) ||
        cart is! int ||
        cart <= 0) {
      return;
    }
    final key = '${status.code}/${event.session}/$response/$company/$document/$route/$stage/$cart';
    if (!_seen.add(key)) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    // O recibo compacto não substitui os modelos completos usados pelas telas.
    Map<String, dynamic>? freshDocument;
    Map<String, dynamic>? freshStage;
    try {
      await Future.wait<void>([
        stages
            .selectConsultation(
              QueryBuilder()
                ..equals('CodEmpresa', company)
                ..equals('CodCarrinhoPercurso', route)
                ..equals('Item', stage),
            )
            .then((values) {
              final current = values.single;
              if (current.codEmpresa != company ||
                  current.codOrigem != document ||
                  current.origem.code != 'SE' ||
                  current.codCarrinhoPercurso != route ||
                  current.item != stage ||
                  current.codCarrinho != cart ||
                  current.situacao != status) {
                throw StateError('Estágio divergente após alteração do carrinho.');
              }
              freshStage = current.toJson();
            }),
        documents
            .selectConsultation(
              QueryBuilder()
                ..equals('CodEmpresa', company)
                ..equals('CodSepararEstoque', document),
            )
            .then((values) {
              final current = values.single;
              if (current.codEmpresa != company || current.codSepararEstoque != document) {
                throw StateError('Separação divergente após alteração do carrinho.');
              }
              freshDocument = current.toJson();
            }),
      ]);
    } catch (error, stack) {
      _seen.remove(key);
      AppLogger.warning(
        'Falha ao reler alteração remota do carrinho',
        tag: 'CartCancellationEvents',
        error: error,
        stackTrace: stack,
      );
    } finally {
      final stageData = freshStage;
      final documentData = freshDocument;
      if (stageData != null) _dispatch(true, stageData, event.session, document: documentData);
      if (documentData != null) _dispatch(false, documentData, event.session);
    }
  }

  void _dispatch(bool cart, Map<String, dynamic> row, String? session, {Map<String, dynamic>? document}) {
    final update = BasicEventModel.create(
      session: session,
      eventType: Event.update,
      data: {
        'Mutation': [row],
        'Separation': ?document,
      },
    );
    for (final listener in _listeners.values.toList()) {
      if (listener.cart != cart) continue;
      try {
        listener.callback(update);
      } catch (error, stack) {
        AppLogger.warning(
          'Falha na atualização da tela após alteração do carrinho',
          tag: 'CartCancellationEvents',
          error: error,
          stackTrace: stack,
        );
      }
    }
  }
}
