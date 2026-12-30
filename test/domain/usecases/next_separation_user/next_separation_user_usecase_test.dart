import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/data/repositories/next_separation_repository_impl.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_params.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_usecase.dart';

void main() {
  late _Socket socket;
  late NextSeparationUserUseCase useCase;
  setUp(() {
    QueueOperator.bind(4, '00000000-0000-4000-8000-000000000001.${'01' * 32}');
    socket = _Socket();
    useCase = NextSeparationUserUseCase(NextSeparationRepositoryImpl(socket: socket));
  });

  tearDown(QueueOperator.clear);

  test('only a signed read of the exact pending document can confirm access', () async {
    socket.receipt['Resultado'] = 'RETOMADA';
    Future<void> confirm() => useCase.revalidate(_createValidParams(), 123, () async => true);
    await confirm();
    expect(socket.payload['Operador'], isNotNull);
    expect(socket.payload['Mutation'].single['CodSepararEstoque'], 123);
    socket.receipt['Resultado'] = 'NOVA';
    await expectLater(confirm(), throwsFormatException);
    socket.receipt['Resultado'] = 'RETOMADA';
    socket.receipt['CodSepararEstoque'] = 124;
    await expectLater(confirm(), throwsFormatException);
    expect(socket.events, List.filled(3, 'session separar.usuario.setor.proxima.revalidar'));
  });

  test('rejects a login change even when the same operator reconnects', () async {
    final result = await useCase(
      _createValidParams(),
      validateAccess: () async {
        QueueOperator.clear();
        return true;
      },
    );
    expect(result.isError(), isTrue);
    expect(socket.events, isEmpty);
  });

  test('should expose only assignment and consultation when using sector socket events', () {
    final sectorEvent = RegExp(r'separar\.usuario\.setor\.[\w.]+');
    final events = <String>{};
    for (final file in Directory('lib').listSync(recursive: true, followLinks: false).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final match in sectorEvent.allMatches(file.readAsStringSync())) {
        events.add(match[0]!);
      }
    }
    expect(events, {
      'separar.usuario.setor.consulta',
      'separar.usuario.setor.proxima',
      'separar.usuario.setor.proxima.revalidar',
    });
  });

  test('should stop after proxima when the server rejects the assignment', () async {
    socket.rejected = true;
    final result = await useCase(_createValidParams(), validateAccess: () async => true);
    expect(result.isError(), isTrue);
    expect(socket.events, ['session separar.usuario.setor.proxima']);
    expect(socket.removed, socket.payload['ResponseIn']);
  });

  test('should never emit when operator changes while waiting for the socket', () async {
    final result = await useCase(_createValidParams(), validateAccess: () async => false);
    expect(result.isError(), true);
    expect(socket.events, isEmpty);
  });

  test('should abandon a request when the socket changes during access validation', () async {
    final result = await useCase(
      _createValidParams(),
      validateAccess: () async {
        socket.id = 'other-session';
        return true;
      },
    );
    expect(result.isError(), true);
    expect(socket.events, isEmpty);
  });

  for (final status in ['NOVA', 'RETOMADA', 'VAZIA']) {
    test('should validate one atomic request when the result is $status', () async {
      socket.receipt['Resultado'] = status;
      if (status == 'VAZIA') socket.receipt['CodSepararEstoque'] = null;
      final result = await useCase(_createValidParams(), validateAccess: () async => true);
      expect(result.isSuccess(), true);
      expect(result.getOrNull()?.codSepararEstoque, status == 'VAZIA' ? null : 123);
      expect(socket.events, ['session separar.usuario.setor.proxima']);
      expect(socket.payload, {
        'Session': 'session',
        'ResponseIn': isNotEmpty,
        'Operador': {'Id': '00000000-0000-4000-8000-000000000001', 'Mac': matches(r'^[a-f0-9]{64}$')},
        'Mutation': [
          {
            'CodEmpresa': 1,
            'CodUsuario': 1,
            'CodSetorEstoque': 100,
            'EstacaoSeparacao': isA<String>().having((s) => s.length, 'length', inInclusiveRange(1, 30)),
          },
        ],
      });
      expect(socket.removed, socket.payload['ResponseIn']);
    });
  }

  test('should block the queue for missing, zero and negative stock sectors', () async {
    for (final sector in <int?>[null, 0, -1]) {
      final user = UserSystemModel.fromJson({..._createTestUserSystemModel().toMap(), 'CodSetorEstoque': sector});
      final params = NextSeparationUserParams(
        codLoginApp: 4,
        codEmpresa: 1,
        codUsuario: 1,
        codSetorEstoque: sector,
        userSystemModel: user,
      );
      expect(params.hasValidSector, false);
      expect((await useCase(params, validateAccess: () async => true)).isError(), true);
    }
    expect(socket.events, isEmpty);
  });

  test('should reject invalid identities before sending', () async {
    for (final params in [
      _createInvalidParams(),
      _createInvalidParams(codEmpresa: 2, codUsuario: 1),
      NextSeparationUserParams(
        codLoginApp: 4,
        codEmpresa: 1,
        codUsuario: 1,
        codSetorEstoque: 0,
        userSystemModel: _createTestUserSystemModel(),
      ),
    ]) {
      expect((await useCase(params, validateAccess: () async => true)).isError(), true);
    }
    expect(socket.events, isEmpty);
  });

  test('should reject double tap and only resume after explicit request when response is lost', () async {
    socket.fail = true;
    final first = useCase(_createValidParams(), validateAccess: () async => true);
    final second = useCase(_createValidParams(), validateAccess: () async => true);
    expect((await second).isError(), true);
    expect((await first).isError(), true);
    expect(socket.events, ['session separar.usuario.setor.proxima']);
    socket.fail = false;
    socket.receipt['Resultado'] = 'RETOMADA';
    expect((await useCase(_createValidParams(), validateAccess: () async => true)).getOrNull()?.codSepararEstoque, 123);
    expect(socket.events, List.filled(2, 'session separar.usuario.setor.proxima'));
  });

  test('a previous request cannot block or unlock the next operator', () async {
    socket.count = -1;
    final first = useCase(_createValidParams(), validateAccess: () async => true);
    await Future<void>.delayed(Duration.zero);
    final old = socket.respond;
    QueueOperator.bind(4, '00000000-0000-4000-8000-000000000002.${'02' * 32}');
    final second = useCase(_createValidParams(), validateAccess: () async => true);
    await Future<void>.delayed(Duration.zero);
    expect(socket.events, hasLength(2));
    old({
      'Mutation': [socket.receipt],
    });
    expect((await first).isError(), true);
    expect((await useCase(_createValidParams(), validateAccess: () async => true)).isError(), true);
    expect(socket.events, hasLength(2));
    socket.respond({
      'Mutation': [socket.receipt],
    });
    expect((await second).isSuccess(), true);
    QueueOperator.clear();
  });

  test('a rejected credential disables subsequent requests', () async {
    socket.count = -1;
    final first = useCase(_createValidParams(), validateAccess: () async => true);
    await Future<void>.delayed(Duration.zero);
    socket.respond({
      'Error': ['FILA_SESSAO_INVALIDA: Entre novamente.'],
    });
    expect((await first).isError(), true);
    expect(QueueOperator.available(4), false);
    expect((await useCase(_createValidParams(), validateAccess: () async => true)).isError(), true);
    expect(socket.events, hasLength(1));
  });

  testWidgets('expiry removes the credential without waiting for a tap', (tester) async {
    QueueOperator.bind(4, '00000000-0000-4000-8000-000000000002.${'02' * 32}');
    final previous = QueueOperator.changes.value;
    await tester.pump(const Duration(hours: 24));
    expect(QueueOperator.available(4), false);
    expect(QueueOperator.changes.value, greaterThan(previous));
  });

  testWidgets('should release the listener without retry when the server never replies', (tester) async {
    socket.count = -1;
    final pending = useCase(_createValidParams(), validateAccess: () async => true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    expect((await pending).isError(), true);
    expect(socket.events, ['session separar.usuario.setor.proxima']);
    expect(socket.removed, socket.payload['ResponseIn']);
  });

  test('should refuse malformed receipts without a second mutation', () async {
    for (final change in <Map<String, dynamic>>[
      {'CodEmpresa': 2},
      {'CodUsuario': 2},
      {'CodSetorEstoque': 2},
      {'CodUsuario': 1.0},
      {'Resultado': 'VAZIA'},
      {'Resultado': 'OUTRA'},
      {'CodSepararEstoque': null},
      {'CodSepararEstoque': 0},
      {'CodSepararEstoque': 2147483648},
      {'CodSepararEstoque': '123'},
      {'extra': 1},
    ]) {
      final original = {...socket.receipt};
      socket.receipt.addAll(change);
      expect(
        (await useCase(_createValidParams(), validateAccess: () async => true)).isError(),
        true,
        reason: change.toString(),
      );
      socket.receipt = original;
    }
    for (final count in [0, 2]) {
      socket.count = count;
      expect((await useCase(_createValidParams(), validateAccess: () async => true)).isError(), true);
    }
    expect(socket.events, List.filled(13, 'session separar.usuario.setor.proxima'));
  });
}

class _Socket {
  String id = 'session';
  final events = <String>[];
  late Map<String, dynamic> payload;
  late void Function(dynamic) respond;
  String? removed;
  int count = 1;
  bool fail = false;
  bool rejected = false;
  Map<String, dynamic> receipt = {
    'CodEmpresa': 1,
    'CodUsuario': 1,
    'CodSetorEstoque': 100,
    'CodSepararEstoque': 123,
    'Resultado': 'NOVA',
  };
  void on(String event, void Function(dynamic) callback) {
    final session = id;
    respond = (body) => callback({'Session': session, 'ResponseIn': event, ...body as Map});
  }

  void off(String event) => removed = event;
  void emit(String event, String body) {
    events.add(event);
    payload = jsonDecode(body) as Map<String, dynamic>;
    if (count < 0) return;
    if (fail) throw Exception('Resposta perdida');
    if (rejected) {
      respond({
        'Error': ['Setor indisponível'],
      });
      return;
    }
    respond({'Mutation': List.filled(count, receipt)});
  }
}

NextSeparationUserParams _createValidParams() {
  return NextSeparationUserParams(
    codLoginApp: 4,
    codEmpresa: 1,
    codUsuario: 1,
    codSetorEstoque: 100,
    userSystemModel: _createTestUserSystemModel(),
  );
}

NextSeparationUserParams _createInvalidParams({int? codEmpresa, int? codUsuario}) {
  return NextSeparationUserParams(
    codLoginApp: 4,
    codEmpresa: codEmpresa ?? 0,
    codUsuario: codUsuario ?? 0,
    codSetorEstoque: 100,
    userSystemModel: _createTestUserSystemModel(),
  );
}

UserSystemModel _createTestUserSystemModel() {
  return UserSystemModel(
    codUsuario: 1,
    nomeUsuario: 'Test User',
    ativo: Situation.ativo,
    codSetorEstoque: 100,
    nomeSetorEstoque: 'Setor Teste',
    codEmpresa: 1,
    nomeEmpresa: 'Empresa Teste',
    codVendedor: 1,
    nomeVendedor: 'Vendedor Teste',
    codLocalArmazenagem: 1,
    nomeLocalArmazenagem: 'Armazem Teste',
    codContaFinanceira: '001',
    nomeContaFinanceira: 'Conta Teste',
    nomeCaixaOperador: 'Caixa Teste',
    permiteSepararForaSequencia: Situation.ativo,
    visualizaTodasSeparacoes: Situation.ativo,
    expedicaoObrigaEscanearPrateleira: Situation.inativo,
    permiteConferirForaSequencia: Situation.ativo,
    visualizaTodasConferencias: Situation.ativo,
    codSetorConferencia: 100,
    nomeSetorConferencia: 'Setor Conferencia',
    codSetorArmazenagem: 100,
    nomeSetorArmazenagem: 'Setor Armazenagem',
    permiteArmazenarForaSequencia: Situation.ativo,
    visualizaTodasArmazenagem: Situation.ativo,
    editaCarrinhoOutroUsuario: Situation.inativo,
    salvaCarrinhoOutroUsuario: Situation.inativo,
    excluiCarrinhoOutroUsuario: Situation.inativo,
    expedicaoEntregaBalcaoPreVenda: Situation.inativo,
  );
}
