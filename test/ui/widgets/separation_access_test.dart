import 'dart:async';
import 'package:data7_expedicao/domain/services/recovery_blocks.dart';
import 'package:data7_expedicao/core/services/barcode_broadcast_service.dart';
import 'package:data7_expedicao/core/services/barcode_scanner_service.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/presentation/viewmodels/config_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/add_cart/barcode_scanner_widget.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/ui/widgets/separation/separation_access.dart';

class _Config extends Fake implements ConfigViewModel {
  @override
  void loadConfigSilent() {}
  @override
  ApiConfig get currentConfig => const ApiConfig(apiUrl: 'test', apiPort: 3001);
}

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

  testWidgets('F11 exige consulta válida após ciência e preserva prioridade do ERP', (tester) async {
    RecoveryBlocks? state = const RecoveryBlocks(true, {7});
    final active = ActiveSeparations()
      ..enableRecovery((_, _) async => state ?? (throw StateError('offline')), (_, _, _, _) async => 7);
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(
          active: active,
          company: 1,
          document: 32,
          cart: 7,
          child: const Scaffold(body: Text('Bipar')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(RecoveryGuard.pending), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
    state = null;
    await tester.tap(find.text('Consultar novamente'));
    await tester.pump();
    expect(find.text(RecoveryGuard.unavailable), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
    state = const RecoveryBlocks(true, {8});
    await tester.tap(find.text('Consultar novamente'));
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
    state = const RecoveryBlocks(true, {7});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text(RecoveryGuard.pending), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
    active.accept(cancel(1));
    await active.recovery!.refresh((1, 32));
    await tester.pump();
    expect(find.textContaining('cancelada pelo ERP'), findsOneWidget);
    expect(find.text('Bipar'), findsNothing);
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

  testWidgets('bipagem parcial antes do bloqueio não volta ao liberar durante o debounce', (tester) async {
    final scanner = BarcodeScannerService();
    locator.registerSingleton(scanner);
    locator.registerSingleton(BarcodeBroadcastService());
    locator.registerSingleton<ConfigViewModel>(_Config());
    addTearDown(() async {
      scanner.dispose();
      await locator.unregister<ConfigViewModel>();
      await locator.unregister<BarcodeBroadcastService>();
      await locator.unregister<BarcodeScannerService>();
    });
    const row = {...keys, 'Situacao': 'AGUARDANDO', 'Bloqueado': false, 'SegundosRestantes': 0};
    final active = ActiveSeparations()..enableLock((_, _) async => CancellationStatus.parse(row), (_, _) {}, (_, _) {});
    final lock = active.lock!..connection(true);
    final scans = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BarcodeScanner(beginScan: () => active.beginEdit(1, 32), onBarcodeScanned: scans.add),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextFormField), '12345678');
    expect(scans, isEmpty);
    lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
    await lock.refresh(1, 32);
    await tester.pump(scanner.debounceTimeout);
    expect(scans, isEmpty);
    await tester.enterText(find.byType(TextFormField), '1234');
    lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
    await lock.refresh(1, 32);
    await tester.enterText(find.byType(TextFormField), '12345678');
    await tester.pump(scanner.debounceTimeout);
    expect(scans, isEmpty);
    await tester.enterText(find.byType(TextFormField), '87654321');
    await tester.pump(scanner.debounceTimeout);
    expect(scans, ['87654321']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reconexão fecha confirmação de salvamento e preserva o aviso de emergência', (tester) async {
    final active = ActiveSeparations();
    final notice = DialogHandle();
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(
          active: active,
          company: 1,
          document: 32,
          child: Builder(
            builder: (context) {
              page = context;
              return const Scaffold(body: Text('Picking'));
            },
          ),
        ),
      ),
    );
    final confirmation = DialogRoutes.show<bool>(
      context: page,
      builder: (_) => const AlertDialog(title: Text('Salvar carrinho?')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Salvar carrinho?'), findsOneWidget);
    unawaited(notice.show(page, (_) => const AlertDialog(title: Text('Emergência')), notice: true));
    await tester.pumpAndSettle();
    active.suspendEditors();
    active.failVerification(1, 32);
    await tester.pumpAndSettle();
    expect(find.text('Salvar carrinho?', skipOffstage: false), findsNothing);
    expect(await confirmation, isNull);
    expect(find.text('Emergência'), findsOneWidget);
    notice.close();
    await tester.pumpAndSettle();
    expect(find.textContaining('Falha na consulta'), findsOneWidget);
    active.verified(1, 32);
    await tester.pump();
    expect(find.text('Picking'), findsOneWidget);
  });

  testWidgets('reabrir após fechar offline exige releitura do documento e da reserva sem toque manual', (tester) async {
    final free = CancellationStatus.parse({
      ...keys,
      'Situacao': 'SEPARANDO',
      'Bloqueado': false,
      'SegundosRestantes': 0,
    });
    final active = ActiveSeparations()..enableLock((_, _) async => free, (_, _) {}, (_, _) {});
    final lock = active.lock!..connection(true);
    final old = Object();
    active.edit(old, 1, 32);
    lock.connection(false);
    active.suspendEditors();
    active.remove(old);
    lock.connection(true);
    final document = Completer<void>();
    var reads = 0;
    active.revalidate = (company, id) async {
      reads++;
      await lock.refresh(company, id);
      await document.future;
      active.verified(company, id);
    };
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
    expect(reads, 1);
    expect(find.text('Bipar'), findsNothing);
    document.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
  });

  testWidgets('liberação confirmada abre o scanner mesmo com a consulta inicial ainda pendente', (tester) async {
    final old = Completer<CancellationStatus>();
    final free = CancellationStatus.parse({
      ...keys,
      'Situacao': 'SEPARANDO',
      'Bloqueado': false,
      'SegundosRestantes': 0,
    });
    var reads = 0;
    final active = ActiveSeparations()
      ..enableLock((_, _) async => ++reads == 1 ? old.future : free, (_, _) {}, (_, _) {});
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
    expect(find.text('Bipar'), findsNothing);
    active.lock!.receive(free);
    await tester.pump();
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
    old.completeError(StateError('resposta antiga'));
    await tester.pump();
    expect(find.text('Bipar'), findsOneWidget);
  });

  testWidgets('retorno sem reconexão reconsulta o ERP mesmo fora do carrinho', (tester) async {
    final reply = Completer<CancellationStatus>();
    var reads = 0;
    final active = ActiveSeparations()
      ..enableLock(
        (_, _) async {
          if (++reads > 1) return reply.future;
          return CancellationStatus.parse({
            ...keys,
            'Situacao': 'SEPARANDO',
            'Bloqueado': false,
            'SegundosRestantes': 0,
          });
        },
        (_, _) {},
        (_, _) {},
      );
    active.lock!.connection(true);
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(active: active, company: 1, document: 32, child: const Text('Editar')),
      ),
    );
    await tester.pump();
    expect(find.text('Editar'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(reads, 2);
    expect(find.text('Editar'), findsNothing);
    reply.complete(
      CancellationStatus.parse({...keys, 'Situacao': 'CANCELADA', 'Bloqueado': false, 'SegundosRestantes': 0}),
    );
    await tester.pump();
    expect(find.text('Editar'), findsNothing);
  });

  testWidgets('reserva livre com documento encerrado exige nova consulta editável para montar o scanner', (
    tester,
  ) async {
    var status = 'SEPARADO PARCIAL';
    final active = ActiveSeparations()
      ..enableLock(
        (_, _) async =>
            CancellationStatus.parse({...keys, 'Situacao': status, 'Bloqueado': false, 'SegundosRestantes': 0}),
        (_, _) {},
        (_, _) {},
      );
    active.lock!.connection(true);
    await tester.pumpWidget(
      MaterialApp(
        home: SeparationAccess(active: active, company: 1, document: 32, child: const Text('Bipar')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bipar', skipOffstage: false), findsNothing);
    expect(find.textContaining('não permite edição'), findsOneWidget);
    status = 'AGUARDANDO';
    await tester.tap(find.text('Consultar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Bipar'), findsOneWidget);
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
