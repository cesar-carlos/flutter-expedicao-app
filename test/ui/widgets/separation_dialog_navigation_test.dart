import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/servidor_emergencia_aviso_model.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/keyboard_toggle_controller.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_dialog_manager.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_flow_controller.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_aviso_dialog.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_cancel_confirmation_dialog.dart';

const _warning = ServidorEmergenciaAvisoModel(
  nivel: 'urgente',
  codigo: 'teste',
  mensagem: 'Aviso de teste',
  acao: 'nenhuma',
  prazoMs: 0,
);

void main() {
  for (final result in _Outcome.values) {
    for (final withWarning in [false, true]) {
      final overlap = withWarning ? 'with a server warning' : 'without an overlay';
      testWidgets('should release picking when save ends in ${result.name} $overlap', (tester) async {
        _simulateConnectedSession();
        final router = await _createRouter(tester);
        final owner = ModalRoute.of(tester.element(find.text('Lista')));
        var canReturnToList = false;
        String? returned;
        unawaited(
          router.push<String>('/picking').then((value) {
            returned = value;
            canReturnToList = owner?.isCurrent == true;
          }),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.text('Edição'));
        final viewModel = _Picking(result);
        final controller = PickingFlowController(
          viewModel: viewModel,
          dialogManager: _createManager(context),
          audioService: _Audio(),
          keyboardController: _Keyboard(),
        );

        addTearDown(controller.dispose);
        var finished = false;
        unawaited(
          controller.finishPicking().then((_) {
            finished = true;
          }),
        );
        await _advanceDialogs(tester);
        if (result != _Outcome.exceptionBeforeConfirmation) {
          await tester.tap(find.text('Confirmar Finalização'));
          await _advanceDialogs(tester);
        }
        expect(find.text('Salvando carrinho...'), findsOneWidget);
        if (withWarning) {
          unawaited(ServidorEmergenciaAvisoDialog.show(tester.element(find.text('Edição')), _warning));
          await _advanceDialogs(tester);
        }
        viewModel.reply.complete();
        await _advanceDialogs(tester);
        if (withWarning) {
          expect(find.text('Entendi').hitTestable(), findsOneWidget);
          await tester.tap(find.text('Entendi'));
          await _advanceDialogs(tester);
        }
        if (result != _Outcome.success) {
          await tester.tap(find.text('Fechar'));
          await _advanceDialogs(tester);
        }

        expect(finished, isTrue);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(returned, result == _Outcome.success ? 'save_cart' : isNull);
        expect(canReturnToList, result == _Outcome.success);
        expect(find.text(result == _Outcome.success ? 'Lista' : 'Edição').hitTestable(), findsOneWidget);
        expect(viewModel.isMonitoring, result != _Outcome.success);
      });
    }
  }

  for (final button in ['Salvar Carrinho', 'Continuar Separando']) {
    testWidgets('should act once when tapping $button twice before the next frame', (tester) async {
      final context = await _showHome(tester);
      final actions = <String>[];
      _createManager(context).showSaveCartAfterSectorCompletedDialog(
        7,
        () => actions.add('Salvar Carrinho'),
        () => actions.add('Continuar Separando'),
      );
      await tester.pumpAndSettle();

      final position = tester.getCenter(find.text(button));
      await tester.tapAt(position);
      await tester.tapAt(position);
      await _advanceDialogs(tester);

      expect(actions, [button]);
      expect(find.text('Lista').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('should handle a new cancellation when the previous dialog is still closing', (tester) async {
    await _showHome(tester);
    final choices = <bool?>[];
    for (final button in ['Não, manter', 'Sim, cancelar']) {
      unawaited(
        DialogRoutes.show<bool>(
          context: tester.element(find.text('Lista')),
          builder: (dialog) => CartCancelConfirmationDialog(
            marks: const [],
            codCarrinho: 3,
            nomeCarrinho: 'Carrinho 3',
            situacaoDescription: 'Separando',
            onKeep: () => DialogRoutes.close(dialog, false),
            onConfirm: () => DialogRoutes.close(dialog, true),
          ),
        ).then(choices.add),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(choices, [false, true]);
    expect(find.text('Lista').hitTestable(), findsOneWidget);
  });
}

Future<BuildContext> _showHome(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Lista'))));
  return tester.element(find.text('Lista'));
}

Future<GoRouter> _createRouter(WidgetTester tester) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Lista')),
      ),
      GoRoute(
        path: '/picking',
        builder: (_, _) => const Scaffold(body: Text('Edição')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

PickingDialogManager _createManager(BuildContext context) {
  final focus = FocusNode();
  addTearDown(focus.dispose);
  return PickingDialogManager(context: context, scanFocusNode: focus);
}

// O indicador de progresso anima continuamente enquanto o servidor está pendente.
Future<void> _advanceDialogs(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void _simulateConnectedSession() {
  SocketConfig.initialize(ApiConfig.defaultConfig);
  SocketConfig.instance
    ..connected = true
    ..id = 'test-session';
  addTearDown(() {
    SocketConfig.instance.connected = false;
    SocketConfig.reset();
  });
}

enum _Outcome { success, failure, timeout, exceptionBeforeConfirmation }

class _Picking extends Fake implements CardPickingViewModel {
  _Picking(this.result);
  final _Outcome result;
  final reply = Completer<void>();
  bool isMonitoring = true;

  @override
  final ExpeditionCartRouteInternshipConsultationModel cart = ExpeditionCartRouteInternshipConsultationModel.fromJson({
    'CodCarrinho': 3,
    'NomeCarrinho': 'Carrinho 3',
    'Origem': 'SE',
    'Situacao': 'SEPARANDO',
  });

  @override
  int get totalItems => 1;
  @override
  int get completedItems => 1;
  @override
  double get progress => 1;
  @override
  List<SeparateItemConsultationModel> get items => const [];
  @override
  void stopCartEventMonitoring() => isMonitoring = false;
  @override
  void startCartEventMonitoring() => isMonitoring = true;

  @override
  Future<Result<SaveSeparationCartSuccess>> saveCart({required ConfirmCartSave confirm}) async {
    if (result != _Outcome.exceptionBeforeConfirmation && !await confirm(1, 0)) {
      return Failure(const BusinessFailure(code: 'SAVE_CANCELLED', message: 'Cancelado'));
    }
    await reply.future;
    return switch (result) {
      _Outcome.success => Success(
        SaveSeparationCartSuccess(
          cart: ExpeditionCartRouteInternshipModel.fromJson(cart.toJson()),
          dataFinalizacao: null,
          horaFinalizacao: null,
          codUsuarioFinalizacao: 1,
          nomeUsuarioFinalizacao: 'Teste',
        ),
      ),
      _Outcome.failure => Failure(const BusinessFailure(message: 'Falha ao salvar')),
      _Outcome.timeout => throw TimeoutException('Tempo esgotado'),
      _Outcome.exceptionBeforeConfirmation => throw StateError('Erro ao carregar o carrinho'),
    };
  }
}

class _Audio extends Fake implements AudioService {
  @override
  Future<void> playSuccess() async {}
  @override
  Future<void> playError() async {}
}

class _Keyboard extends Fake implements KeyboardToggleController {}
