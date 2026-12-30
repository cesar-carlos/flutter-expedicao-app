import 'dart:convert';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';
import 'package:data7_expedicao/data/repositories/scan_review.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/shortage_deletion.dart';
import 'package:data7_expedicao/domain/services/separation_line_edits.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/services/cart_cancellation_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/cart_cancellation_repository.dart';
import 'package:data7_expedicao/data/repositories/stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/stock_shortage_pending_guard.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';
import 'package:data7_expedicao/domain/usecases/delete_item_separation/delete_item_separation_usecase.dart';
import 'package:data7_expedicao/domain/repositories/separate_cart_internship_event_repository.dart';
import 'package:data7_expedicao/presentation/viewmodels/separated_products_viewmodel.dart';

import '../../../support/fake_user_session_service.dart';
import '../../../support/socket_response.dart';

class _Rows<T> extends Fake implements BasicRepository<T>, BasicConsultationRepository<T> {
  final List<T> rows;
  _Rows(this.rows);
  bool fail = false;
  @override
  Future<List<T>> select(QueryBuilder queryBuilder) async {
    if (T == SeparationItemModel || T == SeparateItemModel) expect(queryBuilder.shouldFetchAllPages, isTrue);
    return List.of(rows);
  }

  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async {
    if (fail) throw const DataFailure(message: 'Sem rede');
    return List.of(rows);
  }
}

class _Store extends Fake implements IStockShortagePendingStore {
  StockShortageCommand? saved;
  @override
  Future<StockShortageCommand?> read(String scope, StockShortageLine line) async => saved;
  @override
  Future<void> write(String scope, StockShortageLine line, StockShortageCommand command) async {
    saved = command;
  }

  @override
  Future<void> remove(String scope, StockShortageLine line) async {
    saved = null;
  }

  @override
  Future<List<StockShortageLine>> lines(String scope, int company) async => [StockShortageLine(1, 20, '00001')];
}

class _Inbox extends Fake implements IRecoveryInbox {
  final notices = <RecoveryOutcome>[];
  @override
  Future<void> save(String scope, int login, StockShortageLine line, String uuid, RecoveryOutcome outcome) async {
    notices.add(outcome);
  }

  @override
  Future<void> restore(String scope, int company, int login, bool Function() current) async {}
}

class _Guard extends Fake implements StockShortagePendingGuard {
  @override
  String scopeFor(int user) => 'server|$user';
  bool pending = false;
  @override
  Future<void> ensureResolved(int company, int separation, {String? item}) async {
    if (pending) throw const DataFailure(message: 'Operação pendente');
  }
}

const _key = {
  'CodEmpresa': 1,
  'CodSepararEstoque': 20,
  'CodCarrinho': 5,
  'CodCarrinhoPercurso': 6,
  'ItemCarrinhoPercurso': '00001',
};
const _receipt = {..._key, 'Situacao': 'CANCELADA'};
const _version = '0x0000000000000aAF';
Map<String, dynamic> _row(int i) => {
  ..._key,
  'Item': '0000${i + 5}',
  'CodProduto': 10 + i,
  'CodUnidadeMedida': 'UN',
  'Quantidade': '3.0000',
  'CodSeparador': 1,
  'Situacao': 'QE',
  'DataSeparacao': '2026-12-12',
};
final _cart = ExpeditionCartRouteInternshipConsultationModel.fromJson({
  ..._key,
  'Item': '00001',
  'Origem': 'SE',
  'CodOrigem': 20,
  'CodUsuarioInicio': 1,
  'Situacao': 'SEPARANDO',
  'DataInicio': '2026-12-12',
  'HoraInicio': '10:00:00',
});
final _selected = SeparationItemConsultationModel.fromJson(_row(1));

class _PagedScans extends Fake implements BasicRepository<SeparationItemModel> {
  final _Socket socket;
  _PagedScans(this.socket);
  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) => SocketRequestHelper.select(
    baseEvent: 'separacao.item.select',
    queryBuilder: queryBuilder,
    fromJson: SeparationItemModel.fromJson,
    socket: socket,
  );
}

class _Socket {
  int proofs = 0;
  bool proof = true;
  Map<String, dynamic> changeProof = {};
  final pages = <String>[];
  final id = 'socket-id';
  final listeners = <String, Function>{};
  final writes = <String>[];
  final contexts = <String>[];
  bool otherAuthor = false;
  Map<String, dynamic> overrides = {};
  Map<String, dynamic>? response;
  List<dynamic>? sent;
  void on(String name, Function fn) {
    listeners[name] = fn;
  }

  void off(String name) {
    listeners.remove(name);
  }

  void emit(String name, String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final reply = listeners[data['ResponseIn']]!;
    String encodeReply(Map<String, dynamic> body) => jsonEncode({...responseIdentifiers(data), ...body});
    if (name == 'socket-id separacao.falta.exclusao.consulta') {
      proofs++;
      expect(data.keys, unorderedEquals(['Session', 'ResponseIn', 'Where']));
      final where = data['Where'] as List;
      expect(where, hasLength(10));
      final fields = {for (final e in where) e['key'] as String: e['value']};
      expect(
        fields.keys,
        unorderedEquals([..._key.keys, 'Item', 'CodUsuario', 'CodSetorEstoqueUsuario', 'Ocorrencia', 'ItemMarca']),
      );
      expect(fields['Item'], '00001');
      expect(fields['ItemMarca'], '00006');
      reply(
        encodeReply({
          'Data': [
            if (proof) {...fields, 'Cancelada': true, 'Falta': '0.0000', ...changeProof},
          ],
        }),
      );
      return;
    }
    if (name == 'socket-id separacao.item.select') {
      pages.add(data['Pagination'] as String);
      reply(
        encodeReply({
          'Data': pages.length == 1
              ? List.generate(200, (i) => {..._row(1), 'Item': (10000 + i).toString(), 'Situacao': 'SP'})
              : [_row(1), _row(2)],
        }),
      );
      return;
    }
    if (name == 'socket-id separacao.falta.correcao.contexto') {
      final where = jsonEncode(data['Where']);
      final i = where.contains('00002') ? 2 : 1;
      contexts.add(where);
      if (otherAuthor && i == 2) {
        reply(
          encodeReply({
            'Error': ['[50090] Autor da outra marca.'],
          }),
        );
        return;
      }
      reply(
        encodeReply({
          'Data': [
            {
              ..._key,
              'Item': '0000$i',
              'Revisao': 'a' * 64,
              'CodProduto': 10 + i,
              'CodUnidadeMedida': 'UN',
              'Local': 1,
              'Demanda': '10.0000',
              'Fisico': '7.0000',
              'Falta': '3.0000',
              'Ocorrencia': '10000000-0000-4000-8000-000000000001',
              'ItemMarca': '0000${i + 5}',
              'VersaoQuebra': i == 1 ? _version : '0x0000000000000002',
              ...overrides,
            },
          ],
        }),
      );
    } else {
      writes.add(name);
      sent = data['Mutation'] as List;
      reply(
        encodeReply(
          response ??
              {
                'Mutation': name.endsWith('.delete')
                    ? sent
                    : [
                        {
                          ..._receipt,
                          if (sent!.single['Operacao'] != null) ...{
                            'Operacao': sent!.single['Operacao'].toString().toUpperCase(),
                            'CodUsuario': sent!.single['CodUsuario'],
                          },
                        },
                      ],
              },
        ),
      );
    }
  }
}

class _Physical extends Fake implements DeleteItemSeparationUseCase {}

class _Events extends Fake implements SeparateCartInternshipEventRepository {
  @override
  void addListener(dynamic listener) {}
  @override
  void removeListener(String listenerId) {}
}

void main() {
  late _Socket socket;
  late _Store store;
  late _Inbox inbox;
  bool failReview = false;
  late ShortageDeletion deletion;
  late _Rows<CartStage> stages;
  late _Rows<SeparationItemModel> scans;
  late _Rows<SeparateItemModel> lines;
  late _Guard guard;
  late CancelCartUseCase cancel;
  final reads = <(int, int, int)>[];
  var generation = 1;
  CancelCartUseCase build({
    bool enabled = true,
    bool supervisor = false,
    bool reconciled = true,
    bool paged = false,
    String Function()? version,
    bool blocked = false,
  }) {
    final session = FakeUserSessionService.defaultLoggedInAppUser();
    final user = UserSystemModel.fromJson({
      ...session.userSystemModel!.toMap(),
      'ExcluiCarrinhoOutroUsuario': supervisor ? 'S' : 'N',
    });
    deletion = ShortageDeletion(
      store,
      inbox,
      SeparationLineEdits(),
      ScanReview(stages, lines, scans, socket: socket).proveDeletion,
      (command, background, current) async {
        if (failReview) throw StateError('sem grades');
      },
    );
    return CancelCartUseCase(
      deletion: deletion,
      version: version == null ? null : (_) async => version(),
      generation: () => generation,
      guardItems: blocked
          ? <T>(company, document, edit) async => throw DataFailure(code: 'CART_PENDING', message: 'Pendente')
          : null,
      stages: stages,
      scans: paged ? _PagedScans(socket) : scans,
      lines: lines,
      users: FakeUserSessionService(session: session.copyWith(userSystemModel: user)),
      shortages: StockShortageRepository(socket: socket),
      repository: CartCancellationRepository(
        socket: socket,
        afterCart: (company, document, route) async {
          reads.add((company, document, route));
          return reconciled;
        },
      ),
      guard: guard,
      shortageEnabled: enabled,
    );
  }

  setUp(() {
    reads.clear();
    store = _Store();
    inbox = _Inbox();
    failReview = false;
    socket = _Socket();
    stages = _Rows([_cart]);
    scans = _Rows([
      for (final i in [1, 2]) SeparationItemModel.fromJson(_row(i)),
    ]);
    lines = _Rows([
      for (final i in [1, 2]) SeparateItemModel.fromJson({..._row(i), 'Item': '0000$i'}),
    ]);
    guard = _Guard();
    cancel = build();
  });

  test('reconexão invalida o cancelamento preparado e consome a confirmação', () async {
    final request = (await cancel.prepare(_cart)).getOrThrow();
    generation++;
    expect((await cancel(request)).isError(), isTrue);
    expect((await cancel(request)).isError(), isTrue);
    expect(socket.writes, isEmpty);
  });

  test('pendência surgida após confirmação impede exclusão individual de QE', () async {
    final useCase = build(blocked: true);
    final request = (await useCase.prepare(_cart, selected: _selected)).getOrThrow();
    final result = await useCase(request);
    expect(result.isError(), isTrue);
    expect(socket.writes, isEmpty);
  });
  test('cancelamento confirmado com documento incerto orienta a não repetir', () async {
    final useCase = build(reconciled: false);
    final request = (await useCase.prepare(_cart)).getOrThrow();
    final result = await useCase(request);
    expect(result.isError(), isTrue);
    expect(result.exceptionOrNull().toString(), contains('Carrinho cancelado.'));
    expect(result.exceptionOrNull().toString(), contains('Não repita'));
    expect(socket.writes, ['socket-id separacao.carrinho.cancelar']);
    expect(reads, hasLength(1));
  });

  test('erro de conexão e documento incerto não orientam reenvio', () async {
    final useCase = build(reconciled: false);
    final request = (await useCase.prepare(_cart)).getOrThrow();
    socket.response = {'Error': 'Timeout'};
    final message = AppFailure.forUser((await useCase(request)).exceptionOrNull());
    expect(message, contains('Não repita'));
    expect(message, isNot(contains('Tente novamente')));
    expect(socket.writes, hasLength(1));
  });

  test('busca segunda página do Socket antes da confirmação', () async {
    final request = (await build(paged: true).prepare(_cart)).getOrThrow();
    expect(socket.pages, ['LIMIT=200&OFFSET=0&PAGE=1', 'LIMIT=200&OFFSET=200&PAGE=2']);
    expect(request.marks, hasLength(2));
    expect(socket.writes, isEmpty);
  });

  test('duas QEs após físicos, um comando com as versões confirmadas', () async {
    scans.rows.insertAll(
      0,
      List.generate(201, (i) => SeparationItemModel.fromJson({..._row(1), 'Item': '${i + 10000}', 'Situacao': 'SP'})),
    );
    final request = (await cancel.prepare(_cart)).getOrThrow();
    expect(request.marks.map((e) => e.total.wireValue), ['3.0000', '3.0000']);
    socket.overrides['VersaoQuebra'] = '0x1111111111111111';
    expect((await cancel(request)).isSuccess(), isTrue);
    expect(socket.contexts, hasLength(2));
    expect(socket.writes, ['socket-id separacao.carrinho.cancelar']);
    expect(socket.sent, [
      {
        ..._key,
        'CodUsuario': 1,
        'Quebras': [
          {'ItemMarca': '00006', 'CodProduto': 11, 'VersaoQuebra': _version},
          {'ItemMarca': '00007', 'CodProduto': 12, 'VersaoQuebra': '0x0000000000000002'},
        ],
      },
    ]);
  });
  test('recuperação desempata nos dois sentidos só com encerramento válido em cada uso', () async {
    final original = CartStage.fromJson({
      ..._cart.toJson(),
      'Item': '00002',
      'Situacao': 'SEPARADO',
      'DataFinalizacao': '2026-12-12',
      'HoraFinalizacao': '10:00:02',
    });
    final prior = CartStage.fromJson({
      ..._cart.toJson(),
      'Situacao': 'CANCELADA',
      'DataFinalizacao': '2026-12-12',
      'HoraFinalizacao': '10:00:00',
    });
    stages.rows
      ..clear()
      ..addAll([original, prior]);
    Future<bool> valid() async =>
        await CartStageHistory.recover(
          company: 1,
          cart: 5,
          load: stages.selectConsultation,
          matches: (row) => identical(row, original),
        ) !=
        null;
    expect(await valid(), true);
    stages.rows.add(_cart.copyWith(item: '00003', horaInicio: '10:00:03'));
    expect(await valid(), true);
    stages.rows[1] = prior.copyWith(horaInicio: '09:50:00', horaFinalizacao: '10:00:01');
    expect(await valid(), false, reason: 'anterior começou antes e sobrepôs o original');
    stages.rows[1] = prior.copyWith(horaInicio: '09:50:00', horaFinalizacao: '09:59:59');
    final later = stages.rows.last;
    for (final end in [null, '10:00:02', '27:01:00']) {
      stages.rows[2] = CartStage.fromJson({
        ...later.toJson(),
        'Situacao': 'SEPARADO',
        'DataFinalizacao': '2026-12-12',
        'HoraFinalizacao': end,
      });
      expect(await valid(), false, reason: 'último encerramento inválido $end');
    }
    stages.rows[2] = later.copyWith(dataFinalizacao: later.dataInicio, horaFinalizacao: '11:00:00');
    expect(await valid(), false, reason: 'aberto com encerramento');
    stages.rows[2] = later;
    expect(await valid(), true);
    stages.rows[1] = prior.copyWith(horaFinalizacao: '10:00:01');
    expect(await valid(), false, reason: 'anterior sobreposto');
    stages.rows[1] = CartStage.fromJson({...prior.toJson(), 'HoraFinalizacao': null});
    expect(await valid(), false, reason: 'anterior sem encerramento');
    stages.rows[1] = prior.copyWith(codCarrinhoPercurso: 8);
    expect(await valid(), false);
    stages.rows[1] = prior.copyWith(item: '00004');
    expect(await valid(), false);
    final next = _cart.copyWith(item: '00003', horaInicio: '10:00:02');
    stages.rows
      ..clear()
      ..addAll([next, original, prior]);
    expect(await valid(), true, reason: 'o item maior começa quando termina o original');
    stages.rows[0] = next.copyWith(codCarrinhoPercurso: 7);
    expect(await valid(), false, reason: 'mesmo segundo em outro percurso');
    final intermediate = prior.copyWith(item: '00003', horaInicio: '10:00:02', horaFinalizacao: '10:00:03');
    stages.rows[0] = intermediate;
    stages.rows.insert(0, next.copyWith(item: '00004', horaInicio: '10:00:03'));
    expect(await valid(), true, reason: 'intermediário em ordem não sequencial de consulta');
    for (final time in [null, '25:00:00', '10:00:01', '10:00:04']) {
      stages.rows[1] = CartStage.fromJson({...intermediate.toJson(), 'HoraFinalizacao': time});
      expect(await valid(), false, reason: 'intermediário inválido $time');
    }
    stages.rows[1] = intermediate;
    stages.rows[0] = stages.rows.first.copyWith(codCarrinhoPercurso: 8);
    expect(await valid(), false, reason: 'empate no fim do intermediário em percursos distintos');
    final instant = original.copyWith(horaFinalizacao: '10:00:00');
    stages.rows
      ..clear()
      ..addAll([next.copyWith(horaInicio: '10:00:00'), prior, instant]);
    expect(
      await CartStageHistory.recover(
        company: 1,
        cart: 5,
        load: stages.selectConsultation,
        matches: (row) => identical(row, instant),
      ),
      isNotNull,
    );
  });
  test('should block cancellation when a lower route is more recent or simultaneous', () async {
    for (final time in ['10:00:00', '10:00:01']) {
      stages.rows.add(
        CartStage.fromJson({..._cart.toJson(), 'CodCarrinhoPercurso': 2, 'HoraInicio': time, 'Situacao': 'SEPARADO'}),
      );
      expect((await cancel.prepare(_cart)).isError(), isTrue);
      stages.rows.removeLast();
    }
    expect(socket.writes, isEmpty);
  });

  test('should match each cancellation receipt to the operator and its unique UUID', () async {
    final useCase = build(version: () => 'A' * 64);
    final first = (await useCase.prepare(_cart)).getOrThrow();
    expect((await useCase(first)).isSuccess(), isTrue);
    final sent = socket.sent!.single;
    expect(sent['VersaoEdicao'], 'A' * 64);
    expect(sent['Operacao'], matches(RegExp(r'^[a-f0-9-]{14}4[a-f0-9-]{21}$')));
    socket.response = {
      'Mutation': [
        {..._receipt, 'Operacao': sent['Operacao'], 'CodUsuario': 1},
      ],
    };
    final next = (await useCase.prepare(_cart)).getOrThrow();
    expect((await useCase(next)).isError(), isTrue);
    expect(socket.sent!.single['Operacao'], isNot(sent['Operacao']));
    expect(socket.writes, hasLength(2));
  });

  test('F6 durante a confirmação invalida o cancelamento uma única vez', () async {
    var current = 'A' * 64;
    final useCase = build(version: () => current);
    final request = (await useCase.prepare(_cart)).getOrThrow();
    current = 'B' * 64;
    expect((await useCase(request)).isError(), isTrue);
    current = 'A' * 64;
    expect((await useCase(request)).isError(), isTrue);
    expect(socket.writes, isEmpty);
  });

  test('resposta perdida após commit confere auditoria do estágio sem repetir', () async {
    final original = SeparationItemModel.fromJson({..._row(3), 'Situacao': 'SP'});
    final finalized = SeparationItemModel.fromJson({..._row(4), 'Situacao': 'FN'});
    scans.rows.addAll([original, finalized]);
    expect((await cancel.prepare(_cart)).isError(), isTrue);
    expect(socket.writes, isEmpty);
    scans.rows.last = SeparationItemModel.fromJson({..._row(4), 'Situacao': 'SP'});
    final request = (await cancel.prepare(_cart)).getOrThrow();
    socket.response = {'Error': 'Resposta perdida'};
    expect((await cancel(request)).isError(), isTrue);
    expect(reads, [(1, 20, 6)]);
    stages.rows[0] = CartStage.fromJson({..._cart.toJson(), 'Situacao': 'CANCELADA', 'CodUsuarioFinalizacao': 1});
    scans.rows.clear();
    final audit = _Rows([
      ExpeditionCancellationModel.fromJson({
        'CodEmpresa': 1,
        'CodCancelamento': 1,
        'Origem': 'CP',
        'CodOrigem': 6,
        'ItemOrigem': '00001',
        'CodUsuarioCancelamento': 1,
        'CodMotivoCancelamento': 1,
      }),
    ]);
    final carts = _Rows([
      ExpeditionCartModel.fromJson({..._key, 'Situacao': 'EM SEPARACAO'}),
    ]);
    final review = CartCancellationReview(cancel, audit, carts);
    final cancelled = SeparationItemModel.fromJson({..._row(3), 'Situacao': 'CA'});
    scans.rows.add(SeparationItemModel.fromJson({..._row(4), 'Situacao': 'CA'}));
    await expectLater(review.check(request, confirmed: false), throwsA(isA<AppFailure>()));
    scans.rows.add(cancelled.copyWith(quantidade: 1));
    await expectLater(review.check(request, confirmed: true), throwsA(isA<AppFailure>()));
    scans.rows[1] = cancelled;
    await expectLater(review.check(request, confirmed: false), throwsA(isA<AppFailure>()));
    carts.rows[0] = ExpeditionCartModel.fromJson({..._key, 'Situacao': 'LIBERADO'});
    expect(await review.check(request, confirmed: false), contains('Não repita'));
    audit.rows.clear();
    await expectLater(review.check(request, confirmed: false), throwsA(isA<AppFailure>()));
    expect((await cancel(request)).isError(), isTrue);
    expect(socket.writes, hasLength(1));
  });
  test('lista vazia com falta desligada funciona sem consultar falta', () async {
    scans.rows.clear();
    cancel = build(enabled: false);
    expect((await cancel((await cancel.prepare(_cart)).getOrThrow())).isSuccess(), isTrue);
    expect(socket.contexts, isEmpty);
    expect(socket.sent, [
      {..._key, 'CodUsuario': 1, 'Quebras': []},
    ]);
  });
  test('QE posterior à confirmação vazia gera conflito sem repetir', () async {
    scans.rows.clear();
    final request = (await cancel.prepare(_cart)).getOrThrow();
    scans.rows.add(SeparationItemModel.fromJson(_row(1)));
    socket.response = {'Error': '[50092] Conjunto alterado'};
    expect(AppFailure.forUser((await cancel(request)).exceptionOrNull()), contains('50092'));
    expect((await cancel(request)).isError(), isTrue);
    expect(socket.sent!.single['Quebras'], isEmpty);
    expect(socket.writes, hasLength(1));
  });
  test('lixeira consulta linha solicitada, apaga só a marca com versão original', () async {
    final request = (await cancel.prepare(_cart, selected: _selected)).getOrThrow();
    expect(socket.contexts.single, contains('00001'));
    expect((await cancel(request)).isSuccess(), isTrue);
    expect(socket.writes, ['socket-id separacao.item.delete']);
    expect(socket.sent!.single['Item'], '00006');
    expect(socket.sent!.single['VersaoQuebra'], _version);
    expect(store.saved, isNull);
    expect(socket.proofs, 2);
  });
  test('should verify only the linked QE when another author has the same product and total', () async {
    lines.rows[0] = SeparateItemModel.fromJson({..._row(1), 'Item': '00001', 'QuantidadeFaltaEstoque': '3.0000'});
    lines.rows[1] = SeparateItemModel.fromJson({..._row(1), 'Item': '00002', 'QuantidadeFaltaEstoque': '3.0000'});
    socket.otherAuthor = true;
    scans.rows[0] = SeparationItemModel.fromJson({..._row(1), 'ItemSolicitadoQE': '00001'});
    final request = (await cancel.prepare(_cart, selected: _selected)).getOrThrow();
    expect(socket.contexts.single, contains('00001'));
    expect((await cancel(request)).isSuccess(), true);
    expect(socket.sent!.single, isNot(contains('ItemSolicitadoQE')));
    scans.rows[0] = SeparationItemModel.fromJson({..._row(1), 'ItemSolicitadoQE': '00002'});
    expect((await cancel.prepare(_cart, selected: _selected)).isError(), true);
    expect(socket.writes, hasLength(1));
  });
  test('duas linhas com mesmo produto e unidade permitem somente a marca com vínculo único', () async {
    lines.rows[0] = SeparateItemModel.fromJson({..._row(1), 'Item': '00001', 'QuantidadeFaltaEstoque': '3.0000'});
    lines.rows[1] = SeparateItemModel.fromJson({..._row(1), 'Item': '00002', 'QuantidadeFaltaEstoque': '3.0000'});
    final prepared = await cancel.prepare(_cart, selected: _selected);
    expect(prepared.isSuccess(), true);
    expect(socket.contexts, hasLength(2));
    socket.overrides = {'ItemMarca': '00006'};
    expect((await cancel.prepare(_cart, selected: _selected)).isError(), true);
    expect(socket.writes, isEmpty);
  });
  test('sem resposta, só prova integral e grades atuais liberam a pendência após reinício', () async {
    socket.response = {'Error': 'Resposta perdida'};
    socket.proof = false;
    final request = (await cancel.prepare(_cart, selected: _selected)).getOrThrow();
    expect((await cancel(request)).isError(), true);
    final saved = store.saved!;
    build();
    Future<void> recover() => deletion.run('server|1', StockShortageLine(1, 20, '00001'), saved, () => true);
    socket.proof = true;
    for (final bad in [
      {'CodUsuario': 2},
      {'ItemMarca': '00007'},
      {'Ocorrencia': 'outra'},
      {'Falta': '0.0001'},
      {'Cancelada': false},
    ]) {
      socket.changeProof = bad;
      await expectLater(recover(), throwsA(anything));
      expect(store.saved, isNotNull);
    }
    socket.changeProof = {};
    failReview = true;
    await expectLater(recover(), throwsStateError);
    expect(store.saved, isNotNull);
    failReview = false;
    await recover();
    expect(inbox.notices, [RecoveryOutcome.shortageRemoved]);
    expect(store.saved, isNull);
    expect(socket.writes, ['socket-id separacao.item.delete']);
  });
  for (final invalid in <Map<String, dynamic>>[
    {'VersaoQuebra': null},
    {'VersaoQuebra': '0x1234'},
    {'VersaoQuebra': '0x000000000000000Z'},
    {'CodEmpresa': 2},
    {'CodSepararEstoque': 21},
    {'ItemMarca': '00008'},
    {'CodProduto': 15},
    {'CodUnidadeMedida': 'CX'},
    {'Falta': '2.0000'},
    {'CodCarrinho': 9},
    {'CodCarrinhoPercurso': 9},
    {'ItemCarrinhoPercurso': '00009'},
  ]) {
    test('bloqueia divergência $invalid', () async {
      socket.overrides = invalid;
      expect((await cancel.prepare(_cart, selected: _selected)).isError(), isTrue);
      expect(socket.writes, isEmpty);
    });
  }
  test('supervisor não cancela falta alheia e recurso desligado bloqueia QE', () async {
    expect((await build(enabled: false).prepare(_cart)).isError(), isTrue);
    scans.rows[1] = scans.rows[1].copyWith(codSeparador: 2);
    expect((await build(supervisor: true).prepare(_cart)).isError(), isTrue);
    expect(socket.writes, isEmpty);
  });
  test('bloqueia estágio fechado, vínculo ambíguo e pendência', () async {
    stages.rows.clear();
    stages.rows.add(CartStage.fromJson({..._cart.toJson(), 'Situacao': 'SEPARADO'}));
    expect((await cancel.prepare(_cart)).isError(), isTrue);
    stages.rows[0] = _cart;
    lines.rows.add(lines.rows.first);
    expect((await cancel.prepare(_cart)).isError(), isTrue);
    lines.rows.removeLast();
    guard.pending = true;
    expect((await cancel.prepare(_cart)).isError(), isTrue);
    expect(socket.writes, isEmpty);
  });
  for (final rows in [
    [],
    [_receipt, _receipt],
    [
      {..._receipt, 'CodCarrinho': 99},
    ],
    [
      {..._receipt, 'Situacao': 'SEPARANDO'},
    ],
  ]) {
    test('recibo inválido sem fallback $rows', () async {
      socket.response = {'Mutation': rows};
      expect((await cancel((await cancel.prepare(_cart)).getOrThrow())).isError(), isTrue);
      expect(socket.writes, hasLength(1));
    });
  }
  for (final fail in [false, true]) {
    test('lixeira relê após erro e mantém aviso, falha de leitura=$fail', () async {
      final items = _Rows([_selected]);
      final vm = SeparatedProductsViewModel.withDependencies(items, _Physical(), _Events(), cancel);
      addTearDown(vm.dispose);
      await vm.loadSeparatedProducts(_cart);
      socket.response = {'Error': fail ? '[50092] Versão mudou' : 'Resposta perdida'};
      final ok = await vm.deleteItem(
        _selected,
        confirmMark: (mark) async {
          items.rows.clear();
          items.fail = fail;
          return true;
        },
      );
      expect(ok, isFalse);
      expect(vm.errorMessage, contains(fail ? '50092' : 'autoria'));
      if (fail) {
        expect(vm.errorMessage, contains('Sem rede'));
      } else {
        expect(vm.items, isEmpty);
      }
      expect(socket.writes, hasLength(1));
    });
  }
}
