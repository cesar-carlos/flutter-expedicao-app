import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/ui/widgets/separation/separation_access.dart';

class _Socket {
  String get id => 'session';
  bool emitted = false;
  void on(String event, dynamic callback) {}
  void off(String event) {}
  void emit(String event, String data) {
    emitted = true;
  }
}

void main() {
  const keys = {'CodEmpresa': 1, 'CodSepararEstoque': 32};
  SeparateConsultationModel cancel(int company) => SeparateConsultationModel.fromJson({
    ...keys,
    'CodEmpresa': company,
    'DataEmissao': '2026-12-15',
    'Situacao': 'CANCELADA',
    'Origem': 'OB',
  });

  testWidgets('aviso de outra empresa preserva a edição e cancelamento exato remove o scanner', (tester) async {
    final active = ActiveSeparations();
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(
          active: active,
          company: 1,
          document: 32,
          child: const Scaffold(body: Text('Bipar')),
        ),
      ),
    );
    active.accept(cancel(2));
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
    active.suspendEditors();
    await tester.pump();
    expect(find.text('Bipar'), findsNothing);
    active.failVerification(1, 32);
    await tester.pump();
    expect(find.textContaining('Falha na consulta'), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
    active.revalidate = (company, document) async => active.verified(company, document);
    await tester.tap(find.text('Consultar novamente'));
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
    active.accept(cancel(1));
    await tester.pump();
    expect(find.text('Bipar', skipOffstage: false), findsNothing);
    expect(find.textContaining('cancelada pelo ERP'), findsOneWidget);
    active.clear();
    await tester.pump();
    expect(find.text('Sessão alterada'), findsOneWidget);
    expect(find.text('Bipar', skipOffstage: false), findsNothing);
  });

  testWidgets('consulta antes de montar o scanner e mantém bloqueio após expiração sem resposta válida', (
    tester,
  ) async {
    var reads = 0;
    final active = ActiveSeparations()
      ..enableLock(
        (_, _) async {
          reads++;
          if (reads == 2) throw StateError('offline');
          return CancellationStatus.parse({
            ...keys,
            'Situacao': 'SEPARANDO',
            'Bloqueado': reads == 1,
            'SegundosRestantes': reads == 1 ? 10 : 0,
          });
        },
        (_, _) {},
        (_, _) {},
      );
    active.lock!.connection(true);
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(
          active: active,
          company: 1,
          document: 32,
          child: const Scaffold(body: Text('Bipar')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Bipar', skipOffstage: false), findsNothing);
    expect(find.textContaining('Cancelamento em andamento'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.textContaining('Falha na consulta'), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
    await tester.tap(find.text('Consultar novamente'));
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
  });

  for (final event in [
    'separar.insert',
    'separar.update',
    'separar.delete',
    'separacao.iniciar',
    'separacao.finalizar',
    'separacao.item.insert',
    'separacao.item.update',
    'separacao.item.delete',
    'separacao.carrinho.abrir',
    'separacao.carrinho.salvar',
    'separacao.carrinho.cancelar',
    'separacao.falta.registro',
    'separacao.falta.correcao',
    'carrinho.percurso.insert',
    'carrinho.percurso.update',
    'carrinho.percurso.delete',
    'carrinho.percurso.estagio.insert',
  ]) {
    test('bloqueia $event se o ERP cancelar enquanto aguarda o socket', () async {
      final active = ActiveSeparations();
      final old = SocketRequestHelper.prepareMutation;
      addTearDown(() => SocketRequestHelper.prepareMutation = old);
      SocketRequestHelper.prepareMutation = active.prepareMutation;
      final socket = _Socket();
      var marked = false;
      final future = SocketRequestHelper.mutation<Map<String, dynamic>>(
        socket: socket,
        baseEvent: event,
        entityJson: event.startsWith('carrinho.') ? {'CodEmpresa': 1, 'Origem': 'SE', 'CodOrigem': 32} : keys,
        beforeEmit: () => marked = true,
        fromJson: (row) => row,
      );
      active.accept(cancel(1));
      await expectLater(future, throwsA(isA<DataError>()));
      expect(socket.emitted, isFalse);
      expect(marked, isFalse);
    });
  }
  test('troca de servidor invalida envio antigo e preserva resolução por UUID e outras origens', () {
    final active = ActiveSeparations();
    final pending = active.prepareMutation('separacao.item.insert', keys)!;
    active.accept(cancel(1));
    expect(active.prepareMutation('separacao.carrinho.salvar.resolver', keys), isNull);
    expect(active.prepareMutation('separacao.carrinho.cancelar.resolver', keys), isNull);
    expect(
      active.prepareMutation('carrinho.percurso.insert', {'CodEmpresa': 1, 'Origem': 'CO', 'CodOrigem': 32}),
      isNull,
    );
    active.clear();
    expect(pending, throwsStateError);
    expect(active.prepareMutation('separacao.item.insert', keys), returnsNormally);
  });
}
