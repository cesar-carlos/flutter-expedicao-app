import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'dart:async';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/data/services/document_finalization_events.dart';
import 'package:data7_expedicao/domain/models/event_model/basic_event_model.dart';
import 'package:data7_expedicao/domain/models/event_model/event_listener_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';
import 'package:data7_expedicao/domain/services/event_service.dart';

class CartCancellationEvents {
  static const _id = 'exp-cart-cancellation';
  static final _uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  final Future<void> Function(int company, Set<int> carts)? recoverCarts;
  final ReadCartVersion? version;
  final Future<void> Function(int company, int document)? recoverDocument;
  final String? Function()? session;
  final EventService events;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicConsultationRepository<SeparateConsultationModel> documents;
  final _seen = <String>{};
  final _shortageReads = <(int, int), Object>{};
  final _pendingBalances = <(int, int), ({int? owner, String? event})>{};
  final _readingGeneration = <(int, int), int?>{};
  int? _identity;
  final _listeners =
      <
        String,
        ({
          bool cart,
          EventCallback callback,
          Future<void> Function(int, int)? refresh,
          Future<void> Function(SeparateItemModel)? scan,
        })
      >{};
  final DocumentFinalizationEvents? finalizations;
  CartCancellationEvents(
    this.events,
    this.stages,
    this.documents, {
    this.session,
    this.finalizations,
    this.version,
    this.recoverDocument,
    this.recoverCarts,
  });

  static const _physicalChannels = {'separacao.item.insert.listen', 'separar.item.consulta.update.listen'};
  static const _shortageChannels = [
    ..._physicalChannels,
    'separacao.falta.registro.listen',
    'separacao.falta.correcao.listen',
    'separacao.item.delete.listen',
  ];
  bool _backgroundGrouping = false;
  bool _groupingSubscribed = false;

  // Mantém os avisos ativos entre telas. A sessão e a geração são verificadas em cada aviso.
  void monitorGrouping() {
    _subscribeGrouping();
    _backgroundGrouping = true;
  }

  void _subscribeGrouping() {
    if (_groupingSubscribed) return;
    for (final action in ['agrupar', 'desagrupar']) {
      events.subscribe(
        'conferencia.carrinho.$action.listen',
        EventListenerModel(
          id: '$_id-conferencia-$action',
          allEvent: true,
          event: Event.update,
          callback: (event) => unawaited(_grouping(event, action)),
        ),
      );
    }
    for (final channel in _shortageChannels) {
      events.subscribe(
        channel,
        EventListenerModel(
          id: '$_id-$channel',
          allEvent: !_physicalChannels.contains(channel),
          event: channel.endsWith('.delete.listen')
              ? Event.delete
              : channel.endsWith('.insert.listen')
              ? Event.insert
              : Event.update,
          callback: (event) => unawaited(_shortage(event, channel)),
        ),
      );
    }
    _groupingSubscribed = true;
  }

  void add(EventListenerModel listener, {required bool cart}) {
    if (_listeners.isEmpty) {
      finalizations?.start((document, route, session) {
        final row = document.toJson();
        _dispatch(false, row, session);
        _dispatch(true, null, session, document: row, finalizationRoute: route);
      });
      _subscribeGrouping();
      for (final (action, status) in [
        ('salvar', ExpeditionSituation.conferido),
        ('cancelar', ExpeditionSituation.cancelada),
      ]) {
        events.subscribe(
          'conferencia.carrinho.$action.listen',
          EventListenerModel(
            id: '$_id-conferencia-$action',
            event: Event.update,
            callback: (event) => unawaited(_handle(event, status, conference: true)),
          ),
        );
      }
      for (final (action, status) in [
        ('abrir', ExpeditionSituation.separando),
        ('reabrir', ExpeditionSituation.separando),
        ('recuperar', ExpeditionSituation.separando),
        ('recuperar.itens', ExpeditionSituation.separando),
        ('separarTudo', ExpeditionSituation.separando),
        ('reconferirTudo', ExpeditionSituation.separando),
        ('cancelar', ExpeditionSituation.cancelada),
        ('salvar', ExpeditionSituation.separado),
      ]) {
        events.subscribe(
          'separacao.carrinho.$action.listen',
          EventListenerModel(
            id: '$_id-$action',
            allEvent: action == 'salvar' || action == 'cancelar',
            event: Event.update,
            callback: (event) => unawaited(
              _handle(
                event,
                status,
                bulkCount: switch (action) {
                  'recuperar' || 'recuperar.itens' => 'ItensRecuperados',
                  'separarTudo' => 'ItensAdicionados',
                  'reconferirTudo' => 'ItensRemovidos',
                  _ => null,
                },
                reopening: action == 'reabrir',
              ),
            ),
          ),
        );
      }
    }
    _listeners[listener.id] = (
      cart: cart,
      callback: listener.callback,
      refresh: listener.refreshBalance,
      scan: listener.refreshScan,
    );
    unawaited(retryPendingBalances());
  }

  void remove(String id) {
    if (_listeners.remove(id) != null && _listeners.isEmpty) {
      finalizations?.stop();
      events.unsubscribe('$_id-abrir');
      events.unsubscribe('$_id-reabrir');
      events.unsubscribe('$_id-recuperar');
      events.unsubscribe('$_id-recuperar.itens');
      events.unsubscribe('$_id-separarTudo');
      events.unsubscribe('$_id-reconferirTudo');
      events.unsubscribe('$_id-cancelar');
      events.unsubscribe('$_id-salvar');
      if (!_backgroundGrouping) {
        events.unsubscribe('$_id-conferencia-agrupar');
        events.unsubscribe('$_id-conferencia-desagrupar');
        for (final channel in _shortageChannels) {
          events.unsubscribe('$_id-$channel');
        }
        _groupingSubscribed = false;
      }
      events.unsubscribe('$_id-conferencia-salvar');
      events.unsubscribe('$_id-conferencia-cancelar');
    }
  }

  void _syncIdentity() {
    if (_identity != finalizations?.identity) {
      _identity = finalizations?.identity;
      _seen.clear();
    }
  }

  Future<void> _shortage(BasicEventModel event, String channel) async {
    final rows = event.data?['Mutation'];
    final response = event.data?['ResponseIn'];
    if (finalizations?.acceptsEvents == false ||
        (event.session?.trim().isEmpty ?? true) ||
        event.data?['Error'] != null ||
        response is! String ||
        response.trim().isEmpty ||
        rows is! List ||
        rows.isEmpty ||
        (rows.length != 1 && channel != "separar.item.consulta.update.listen") ||
        rows.first is! Map) {
      return;
    }
    final row = rows.first as Map;
    final company = row['CodEmpresa'];
    final document = row['CodSepararEstoque'];
    if (rows
        .skip(1)
        .any(
          (other) =>
              other is! Map ||
              other['CodEmpresa'] != company ||
              other['CodSepararEstoque'] != document ||
              other['CodProduto'] != row['CodProduto'] ||
              other['Item'] is! String ||
              !RegExp(r'^(?!00000)\d{5}$').hasMatch(other['Item']),
        )) {
      return;
    }
    final item = row['Item'];
    final operation = row['Operacao'];
    final deletion = channel.endsWith('.delete.listen');
    if (company is! int ||
        company <= 0 ||
        company > 2147483647 ||
        document is! int ||
        document <= 0 ||
        document > 2147483647 ||
        item is! String ||
        !RegExp(r'^\d{5}$').hasMatch(item) ||
        item == '00000') {
      return;
    }
    final physical = _physicalChannels.contains(channel) || (deletion && row['Situacao'] == 'SP');
    if (physical) {
      if (event.session == session?.call() ||
          row['CodProduto'] is! int ||
          row['CodProduto'] <= 0 ||
          (channel == 'separacao.item.insert.listen' && row['Situacao'] != 'SP')) {
        return;
      }
    } else if (deletion) {
      if (row['Situacao'] != 'QE') return;
    } else if (row.length != 4 ||
        operation is! String ||
        !RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$').hasMatch(operation)) {
      return;
    }
    if (finalizations?.acceptsCompany(company) == false) return;
    _syncIdentity();
    final key = physical || deletion
        ? 'saldo/${finalizations?.generation}/$company/$document/${event.session}/$response'
        : '$channel/$_identity/$company/$document/${operation.toLowerCase()}';
    if (!_seen.add(key)) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    await refreshBalance(company, document, source: event.session, key: key);
  }

  Future<void> retryPendingBalances({(int, int)? only}) async {
    _pendingBalances.removeWhere((_, pending) => pending.owner != finalizations?.identity);
    for (final target in _pendingBalances.keys.toList()) {
      if (finalizations?.acceptsEvents == false) return;
      final pending = _pendingBalances[target];
      if ((only != null && target != only) ||
          pending == null ||
          pending.owner != finalizations?.identity ||
          (_shortageReads.containsKey(target) && _readingGeneration[target] == finalizations?.generation)) {
        continue;
      }
      await refreshBalance(target.$1, target.$2, key: pending.event, retry: true);
    }
  }

  Future<void> refreshBalance(
    int company,
    int document, {
    String? source,
    String? key,
    SeparateItemModel? localScan,
    bool requireConfirmation = false,
    bool requireActiveBalance = true,
    bool retry = false,
  }) async {
    final generation = finalizations?.generation;
    if (finalizations?.acceptsEvents == false || finalizations?.acceptsCompany(company) == false) {
      if (requireConfirmation) throw StateError('Sessão alterada');
      return;
    }
    if (localScan != null && (localScan.codEmpresa != company || localScan.codSepararEstoque != document)) {
      throw StateError('Bipagem de outro documento.');
    }
    final recover = recoverDocument;
    final target = (company, document);
    final request = Object();
    _shortageReads[target] = request;
    _readingGeneration[target] = generation;
    final owner = finalizations?.identity;
    if (!requireConfirmation) _pendingBalances[target] = (owner: owner, event: key);
    try {
      if (source == null || source != session?.call()) finalizations?.active.balanceChanged(company, document);
      await Future.wait<void>([
        _refreshListeners(true, company, document, source, localScan: localScan),
        if (recover != null) recover(company, document),
        if (retry || requireConfirmation || _listeners.values.any((listener) => !listener.cart))
          documents
              .selectConsultation(
                QueryBuilder()
                  ..equals('CodEmpresa', company)
                  ..equals('CodSepararEstoque', document),
              )
              .then<void>((rows) async {
                if (_shortageReads[target] != request ||
                    generation != finalizations?.generation ||
                    finalizations?.acceptsEvents == false) {
                  if (requireConfirmation) throw StateError('Releitura substituída');
                  return;
                }
                final current = rows.single;
                if (current.codEmpresa != company || current.codSepararEstoque != document) {
                  throw StateError('Documento divergente após alteração de falta.');
                }
                if (current.situacao == ExpeditionSituation.cancelada) {
                  finalizations?.active.accept(current);
                  if (requireConfirmation && requireActiveBalance) {
                    throw StateError('Cancelamento pelo ERP exige conferir a auditoria SE.');
                  }
                }
                await _refreshListeners(false, company, document, source, row: current.toJson());
              }),
      ]);
      if (_shortageReads[target] != request ||
          generation != finalizations?.generation ||
          finalizations?.acceptsEvents == false) {
        if (requireConfirmation) throw StateError('Releitura substituída');
        return;
      }
      if (requireConfirmation && requireActiveBalance && finalizations?.active.cancelled(company, document) == true) {
        throw StateError('Separação cancelada durante a conferência do saldo.');
      }
      _pendingBalances.remove(target);
    } catch (error, stack) {
      if (requireConfirmation) rethrow;
      if (_shortageReads[target] == request &&
          owner == finalizations?.identity &&
          generation == finalizations?.generation) {
        if (retry) {
          _seen.remove(key);
        } else {
          scheduleMicrotask(() => unawaited(retryPendingBalances(only: target)));
        }
      }
      AppLogger.warning(
        'Pendência mantida após alteração de falta',
        tag: 'CartCancellationEvents',
        error: error,
        stackTrace: stack,
      );
    } finally {
      if (_shortageReads[target] == request) {
        _shortageReads.remove(target);
        _readingGeneration.remove(target);
      }
    }
  }

  Future<void> _grouping(BasicEventModel event, String action) async {
    final recover = recoverCarts;
    if (recover == null || finalizations?.acceptsEvents == false || (event.session?.trim().isEmpty ?? true)) return;
    final rows = event.data?['Mutation'];
    final response = event.data?['ResponseIn'];
    if (event.data?['Error'] != null ||
        response is! String ||
        response.trim().isEmpty ||
        rows is! List ||
        rows.length != 1 ||
        rows.single is! Map) {
      return;
    }
    final row = rows.single as Map;
    final operation = row['Operacao'];
    final sources = row['Origens'];
    bool code(dynamic value) => value is int && value > 0 && value <= 2147483647;
    bool item(dynamic value) => value is String && value != '00000' && RegExp(r'^\d{5}$').hasMatch(value);
    if (row.length != 10 ||
        operation is! String ||
        !_uuidV4.hasMatch(operation) ||
        row['Situacao'] != (action == 'agrupar' ? 'AGRUPADO' : 'CONFERIDO') ||
        !code(row['CodEmpresa']) ||
        !code(row['CodConferir']) ||
        !code(row['CodUsuario']) ||
        !code(row['CodCarrinhoPercurso']) ||
        !code(row['CodCarrinhoAgrupador']) ||
        !item(row['ItemDestino']) ||
        sources is! List ||
        sources.isEmpty ||
        sources.length > 1500 ||
        row['Todos'] is! bool ||
        (row['Todos'] == false && sources.length != 1)) {
      return;
    }
    final carts = <int>{row['CodCarrinhoAgrupador']};
    final stages = <String>{row['ItemDestino']};
    final links = <String>{};
    for (final source in sources) {
      if (source is! Map ||
          source.length != 3 ||
          !code(source['CodCarrinho']) ||
          !carts.add(source['CodCarrinho']) ||
          !item(source['ItemCarrinhoPercurso']) ||
          !stages.add(source['ItemCarrinhoPercurso']) ||
          !item(source['ItemAgrupamento']) ||
          !links.add(source['ItemAgrupamento'])) {
        return;
      }
    }
    final key = '$action/${finalizations?.generation}/${row['CodEmpresa']}/${operation.toLowerCase()}';
    if (!_seen.add(key)) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    try {
      await recover(row['CodEmpresa'], carts);
    } catch (error, stack) {
      _seen.remove(key);
      AppLogger.warning(
        'Falha na recuperação após agrupamento',
        tag: 'CartCancellationEvents',
        error: error,
        stackTrace: stack,
      );
    }
  }

  Future<void> _handle(
    BasicEventModel event,
    ExpeditionSituation status, {
    String? bulkCount,
    bool reopening = false,
    bool conference = false,
  }) async {
    if (finalizations?.acceptsEvents == false) return;
    final generation = finalizations?.generation;
    _syncIdentity();
    final rows = event.data?['Mutation'];
    final response = event.data?['ResponseIn'];
    if (rows is! List || rows.length != 1 || rows.single is! Map || response is! String || response.trim().isEmpty) {
      return;
    }
    final row = rows.single as Map;
    if (reopening && (row.length != 6 || (event.session?.trim().isEmpty ?? true) || event.data?['Error'] != null)) {
      return;
    }
    final bulk = bulkCount != null;
    final recovery = bulkCount == 'ItensRecuperados';
    final closing =
        !conference && !bulk && (status == ExpeditionSituation.separado || status == ExpeditionSituation.cancelada);
    final identified = closing && (row.containsKey('Operacao') || row.containsKey('CodUsuario'));
    if (closing && !identified && row.length != 6) return;
    if (identified &&
        (row.length != 8 ||
            row['CodUsuario'] is! int ||
            (row['CodUsuario'] as int) <= 0 ||
            row['Operacao'] is! String ||
            !_uuidV4.hasMatch(row['Operacao'] as String) ||
            (event.session?.trim().isEmpty ?? true) ||
            event.data?['Error'] != null)) {
      return;
    }
    if (conference || bulk) {
      final user = row['CodUsuario'];
      final cancellation = conference && status == ExpeditionSituation.cancelada;
      final conferenceCount = cancellation ? 'ItensCancelados' : 'ItensFinalizados';
      final count = row[bulkCount ?? conferenceCount];
      final operation = row['Operacao'];
      if ((conference && !_listeners.values.any((listener) => listener.cart)) ||
          (event.session?.trim().isEmpty ?? true) ||
          event.data?['Error'] != null ||
          (recovery ? !_validRecovery(row) : row.length != (bulk ? 8 : 9) || user is! int || user <= 0) ||
          count is! int ||
          count < (cancellation ? 0 : 1) ||
          operation is! String ||
          !_uuidV4.hasMatch(operation)) {
        return;
      }
    }
    final company = row['CodEmpresa'],
        document = row[conference ? 'CodConferir' : 'CodSepararEstoque'],
        route = row['CodCarrinhoPercurso'],
        stage = row['ItemCarrinhoPercurso'],
        cart = row['CodCarrinho'];
    if ((!bulk && row['Situacao'] != status.code) ||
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
    final monitor = finalizations;
    if (recovery && monitor?.acceptsCompany(company) == false) return;
    final reconcile =
        !conference &&
        monitor != null &&
        (status == ExpeditionSituation.separado || status == ExpeditionSituation.cancelada);
    if (reconcile && ((event.session?.trim().isEmpty ?? true) || event.data?['Error'] != null)) return;
    final key = conference || bulk || identified
        ? '${bulkCount ?? (conference ? "CO" : "SE")}/${status.code}/$company/${(row['Operacao'] as String).toLowerCase()}'
        : '$reopening/$generation/${status.code}/${event.session}/$response/$company/$document/$route/$stage/$cart';
    if (!_seen.add(key)) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    if (recovery) {
      unawaited(monitor?.active.recovery?.refresh((company, document), suspend: true));
    }
    if (bulk) {
      // Invalida antes de qualquer consulta, mesmo se a releitura do documento falhar.
      _dispatch(
        true,
        null,
        event.session,
        bulkSeparation: {
          'CodEmpresa': company,
          'CodSepararEstoque': document,
          'CodCarrinhoPercurso': route,
          'ItemCarrinhoPercurso': stage,
          'CodCarrinho': cart,
        },
      );
    }
    if (!conference && (reopening || bulk || status != ExpeditionSituation.separando)) {
      final recover = recoverDocument;
      if (recover != null) {
        unawaited(
          recover(company, document).catchError((Object error, StackTrace stack) {
            AppLogger.warning(
              'Pendência mantida após aviso do carrinho',
              tag: 'CartCancellationEvents',
              error: error,
              stackTrace: stack,
            );
          }),
        );
      }
    }
    // O recibo compacto não substitui os modelos completos usados pelas telas.
    Map<String, dynamic>? freshDocument;
    Map<String, dynamic>? freshStage;
    try {
      await Future.wait<void>([
        if (reopening && version != null)
          version!((company: company, document: document, cart: cart, route: route, item: stage)).then<void>((_) {}),
        if (reopening)
          CartStageHistory.recover(
            company: company,
            cart: cart,
            load: stages.selectConsultation,
            matches: (s) =>
                s.origem.code == 'SE' &&
                s.codOrigem == document &&
                s.codCarrinhoPercurso == route &&
                s.item == stage &&
                s.situacao == status,
          ).then((history) {
            if (history == null) throw StateError('Reabertura sem estágio atual válido.');
            freshStage = history.original.toJson();
          })
        else if (!bulk)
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
                    current.origem.code != (conference ? 'CO' : 'SE') ||
                    current.codCarrinhoPercurso != route ||
                    current.item != stage ||
                    current.codCarrinho != cart ||
                    current.situacao != status) {
                  throw StateError('Estágio divergente após alteração do carrinho.');
                }
                freshStage = current.toJson();
              }),
        if (reconcile)
          monitor.afterCart(company, document, route).then((valid) {
            if (!valid && generation == monitor.generation) _seen.remove(key);
          }),
        if (!conference && !reconcile)
          documents
              .selectConsultation(
                QueryBuilder()
                  ..equals('CodEmpresa', company)
                  ..equals('CodSepararEstoque', document),
              )
              .then((values) {
                final current = values.single;
                if (current.codEmpresa != company ||
                    current.codSepararEstoque != document ||
                    (reopening && current.situacao != ExpeditionSituation.separando)) {
                  throw StateError('Separação divergente após alteração do carrinho.');
                }
                freshDocument = current.toJson();
              }),
      ]);
    } catch (error, stack) {
      if (reopening) {
        freshStage = null;
        freshDocument = null;
      }
      if (generation == finalizations?.generation) _seen.remove(key);
      AppLogger.warning(
        'Falha ao reler alteração remota do carrinho',
        tag: 'CartCancellationEvents',
        error: error,
        stackTrace: stack,
      );
    } finally {
      final stageData = freshStage;
      final documentData = freshDocument;
      if (generation == finalizations?.generation) {
        if (stageData != null) _dispatch(true, stageData, event.session, document: documentData);
        if (documentData != null) _dispatch(false, documentData, event.session);
      }
    }
  }

  bool _validRecovery(Map row) {
    final source = row['CodSepararEstoqueOrigem'];
    final route = row['CodCarrinhoPercursoOrigem'];
    final stage = row['ItemCarrinhoPercursoOrigem'];
    return row.length == 11 &&
        row['Situacao'] == 'SEPARANDO' &&
        source is int &&
        source > 0 &&
        route is int &&
        route > 0 &&
        stage is String &&
        RegExp(r'^\d{5}$').hasMatch(stage) &&
        stage != '00000' &&
        row['ItensRecuperados'] is int &&
        (row['ItensRecuperados'] as int) <= 99999;
  }

  Future<void> _refreshListeners(
    bool cart,
    int company,
    int document,
    String? source, {
    Map<String, dynamic>? row,
    SeparateItemModel? localScan,
  }) async {
    final event = BasicEventModel.create(
      session: source,
      eventType: Event.update,
      data: {
        'Mutation': [?row],
        if (!cart) 'ConfirmBalance': true,
        if (cart) 'BulkSeparation': {'CodEmpresa': company, 'CodSepararEstoque': document, 'Falta': true},
      },
    );
    final listeners = _listeners.values.where((l) => l.cart == cart).toList();
    await Future.wait<void>(
      listeners.map((listener) async {
        final scan = listener.scan;
        if (localScan != null && scan != null) return scan(localScan);
        final refresh = listener.refresh;
        if (refresh != null) return refresh(company, document);
        final callback = listener.callback;
        if (callback is Future<void> Function(BasicEventModel)) return callback(event);
        callback(event);
      }),
    );
  }

  void _dispatch(
    bool cart,
    Map<String, dynamic>? row,
    String? session, {
    Map<String, dynamic>? document,
    int? finalizationRoute,
    Map<String, dynamic>? bulkSeparation,
  }) {
    final update = BasicEventModel.create(
      session: session,
      eventType: Event.update,
      data: {
        'Mutation': [?row],
        'FinalizationRoute': ?finalizationRoute,
        'BulkSeparation': ?bulkSeparation,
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
