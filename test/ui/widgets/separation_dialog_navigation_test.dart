import 'dart:async';

import 'common/emergency_fakes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/presentation/coordinators/cart_separation_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_items_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/servidor_emergencia_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/keyboard_toggle_controller.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_dialog_manager.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/picking_flow_controller.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_host.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_cancel_confirmation_dialog.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/carts_list_view.dart';
import 'package:data7_expedicao/ui/widgets/separation/separation_access.dart';

void main() {
  for (final duringSave in [true, false]) {
    testWidgets('ERP fecha só a espera ou confirmação do picking durante aviso, salvando=$duringSave', (tester) async {
      _simulateConnectedSession();
      final active = ActiveSeparations();
      final warnings = TestWarnings();
      final router = await _createRouter(tester, TestSession(), warnings, active: active);
      unawaited(router.push<void>('/picking'));
      await tester.pumpAndSettle();
      final vm = _Picking(_Outcome.success);
      final controller = PickingFlowController(
        viewModel: vm,
        dialogManager: _createManager(tester.element(find.text('Edição'))),
        audioService: _Audio(),
        keyboardController: _Keyboard(),
      );
      addTearDown(controller.dispose);
      final finished = controller.finishPicking();
      await _advanceDialogs(tester);
      if (duringSave) {
        await tester.tap(find.text('Confirmar Finalização'));
        await _advanceDialogs(tester);
        expect(find.text('Salvando carrinho...'), findsOneWidget);
      } else {
        expect(find.text('Confirmar Finalização'), findsOneWidget);
      }
      warnings.send('Aviso');
      await _advanceDialogs(tester);
      active.accept(
        SeparateConsultationModel.fromJson({
          'CodEmpresa': 1,
          'CodSepararEstoque': 32,
          'Situacao': 'CANCELADA',
          'DataEmissao': '2026-12-15',
          'Origem': 'OB',
        }),
      );
      await _advanceDialogs(tester);
      expect(find.text('Entendi').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Entendi'));
      await _advanceDialogs(tester);
      expect(find.text('Salvando carrinho...'), findsNothing);
      expect(find.text('Confirmar Finalização'), findsNothing);
      expect(find.textContaining('cancelada pelo ERP'), findsOneWidget);
      vm.reply.complete();
      await _advanceDialogs(tester);
      await finished;
      expect(find.textContaining('cancelada pelo ERP'), findsOneWidget);
      expect(vm.saves, 1);
    });
  }
  testWidgets('mantém o estado de cada cartão ao reordenar e inserir estágios', (tester) async {
    final vm = _Carts();
    addTearDown(vm.reloaded.dispose);
    final first = _Picking(_Outcome.success).cart.copyWith(codEmpresa: 1, codCarrinhoPercurso: 3, item: '00001');
    final other = first.copyWith(codCarrinhoPercurso: 4);
    final added = first.copyWith(item: '00002');
    Widget list() => MaterialApp(
      home: Scaffold(body: CartsListView(viewModel: vm)),
    );
    Finder card(ExpeditionCartRouteInternshipConsultationModel cart) =>
        find.byWidgetPredicate((w) => w is CartItemCard && identical(w.cartRouteInternshipConsultation, cart));
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    vm.carts = [first, other];
    await tester.pumpWidget(list());
    final original = tester.state(card(first));
    final second = tester.state(card(other));
    vm.carts = [added, other, first];
    await tester.pumpWidget(list());
    expect(tester.state(card(first)), same(original));
    expect(tester.state(card(other)), same(second));
    expect(tester.state(card(added)), isNot(same(original)));
  });
  for (final removed in [true, false]) {
    testWidgets('bloqueia salvamento durante avisos por ${removed ? "carrinho removido" : "troca de operador"}', (
      tester,
    ) async {
      _simulateConnectedSession();
      final coordinator = _CartCoordinator()..initialRead = Completer<void>();
      final vm = _Carts();
      addTearDown(vm.reloaded.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CartItemCard(
                cartRouteInternshipConsultation: _Picking(_Outcome.success).cart,
                viewModel: vm,
                coordinator: coordinator,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Salvar'));
      final context = tester.element(find.byType(CartItemCard));
      final first = DialogHandle();
      final second = DialogHandle();
      unawaited(first.show(context, (_) => const AlertDialog(title: Text('Primeiro')), notice: true));
      coordinator.initialRead!.complete();
      await _advanceDialogs(tester);
      if (removed) {
        vm.exists = false;
      } else {
        coordinator.operatorId = 2;
      }
      first.close();
      unawaited(second.show(context, (_) => const AlertDialog(title: Text('Segundo')), notice: true));
      await _advanceDialogs(tester);
      expect(find.text('Segundo').hitTestable(), findsOneWidget);
      second.close();
      await _advanceDialogs(tester);
      expect(coordinator.saves, 0);
      expect(find.textContaining('Confira o operador'), findsOneWidget);
      expect(find.text('Finalizando carrinho...'), findsNothing);
    });
  }
  for (final success in [true, false]) {
    testWidgets('mantém resultado do cartão após recarga durante aviso (sucesso=$success)', (tester) async {
      _simulateConnectedSession();
      final coordinator = _CartCoordinator();
      final vm = _Carts();
      addTearDown(vm.reloaded.dispose);
      final cart = _Picking(_Outcome.success).cart;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: vm.reloaded,
              builder: (_, refreshed, _) => refreshed
                  ? const Text('Lista atualizada')
                  : SingleChildScrollView(
                      child: CartItemCard(
                        cartRouteInternshipConsultation: cart,
                        viewModel: vm,
                        coordinator: coordinator,
                      ),
                    ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Salvar'));
      await _advanceDialogs(tester);
      expect(find.text('Finalizando carrinho...'), findsOneWidget);
      final notice = DialogHandle();
      unawaited(
        notice.show(
          tester.element(find.byType(CartItemCard)),
          (_) => const AlertDialog(title: Text('Aviso')),
          notice: true,
        ),
      );
      await _advanceDialogs(tester);
      coordinator.reply.complete(
        success
            ? FinalizeCartSuccess(
                SaveSeparationCartSuccess(
                  cart: ExpeditionCartRouteInternshipModel.fromJson(cart.toJson()),
                  dataFinalizacao: null,
                  horaFinalizacao: null,
                  codUsuarioFinalizacao: 1,
                  nomeUsuarioFinalizacao: 'Teste',
                ),
              )
            : const FinalizeCartFailure(BusinessFailure(message: 'Falha no cartão')),
      );
      await _advanceDialogs(tester);
      expect(find.byType(CartItemCard), findsNothing);
      expect(find.text('Aviso').hitTestable(), findsOneWidget);
      notice.close();
      await tester.pumpAndSettle();
      expect(find.text(success ? 'Carrinho #3 finalizado com sucesso!' : 'Falha no cartão'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Lista atualizada').hitTestable(), findsOneWidget);
    });
  }
  testWidgets('solicita retomada se outro diálogo impedir a abertura da prateleira', (tester) async {
    final context = await _showHome(tester);
    final blocker = DialogHandle();
    unawaited(blocker.show(context, (_) => const AlertDialog(title: Text('Outra ação'))));
    await tester.pumpAndSettle();
    final flow = PickingFlowController(
      viewModel: _Picking(_Outcome.success),
      dialogManager: _createManager(context),
      audioService: _Audio(),
      keyboardController: _Keyboard(),
    );
    addTearDown(flow.dispose);
    var resumes = 0;
    await flow.showShelfScanDialog(
      context,
      SeparateItemConsultationModel.fromJson({'Endereco': '01-A'}),
      onShelfScanCompleted: () => resumes++,
    );
    expect(resumes, 1);
    expect(find.text('Outra ação').hitTestable(), findsOneWidget);
    blocker.close();
    await tester.pumpAndSettle();
  });

  for (final confirmed in [true, false]) {
    testWidgets('preserva a rota após erro de recarga (confirmado=$confirmed)', (tester) async {
      _simulateConnectedSession();
      final socket = TestSession();
      final warnings = TestWarnings();
      final error = ValueNotifier(false);
      final router = await _createRouter(tester, socket, warnings, error: error);
      String? returned;
      unawaited(
        router.push<String>('/picking').then((value) {
          returned = value;
        }),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.text('Edição'));
      final vm = _Picking(_Outcome.success);
      final flow = PickingFlowController(
        viewModel: vm,
        dialogManager: _createManager(context),
        audioService: _Audio(),
        keyboardController: _Keyboard(),
      );
      unawaited(flow.finishPicking());
      await _advanceDialogs(tester);
      expect(vm.isMonitoring, isTrue);
      if (confirmed) {
        await tester.tap(find.text('Confirmar Finalização'));
        await _advanceDialogs(tester);
      }
      warnings.send('Aviso');
      await _advanceDialogs(tester);
      error.value = true;
      vm.reloadFailed();
      flow.dispose();
      await _advanceDialogs(tester);
      expect(context.mounted, isFalse);
      expect(find.text('Confirmar Finalização'), findsNothing);
      await tester.tap(find.text('Entendi'));
      await _advanceDialogs(tester);
      if (confirmed) {
        expect(find.text('Salvando carrinho...').hitTestable(), findsOneWidget);
        vm.reply.complete();
      }
      await _advanceDialogs(tester);
      expect(returned, confirmed ? 'save_cart' : isNull);
      expect(find.text(confirmed ? 'Lista' : 'Erro').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('invalida conclusão de setor sob aviso sem fechar o aviso', (tester) async {
    final context = await _showHome(tester);
    final valid = ValueNotifier(true);
    _createManager(context).showSaveCartAfterSectorCompletedDialog(
      7,
      () => fail('Não salvar'),
      () {},
      changes: valid,
      valid: () => valid.value,
    );
    await tester.pumpAndSettle();
    final overlay = DialogHandle();
    unawaited(overlay.show(context, (_) => const AlertDialog(title: Text('Aviso')), notice: true));
    await tester.pumpAndSettle();
    valid.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Aviso').hitTestable(), findsOneWidget);
    overlay.close();
    await tester.pumpAndSettle();
    expect(find.text('Salvar Carrinho'), findsNothing);
  });

  for (final result in _Outcome.values) {
    for (final (overlap, withWarning, endSession) in [
      ('without an overlay', false, false),
      ('with a server warning', true, false),
      ('with a warning and session end', true, true),
      ('with session end in the same frame', false, true),
    ]) {
      testWidgets('should release picking when save ends in ${result.name} $overlap', (tester) async {
        _simulateConnectedSession();
        final socket = TestSession();
        final warnings = TestWarnings();
        final router = await _createRouter(tester, socket, warnings);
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
          warnings.send('Aviso');
          await _advanceDialogs(tester);
        }
        if (endSession) socket.endSession();
        viewModel.reply.complete();
        await _advanceDialogs(tester);
        if (withWarning) {
          expect(find.text('Entendi').hitTestable(), findsOneWidget);
          await tester.tap(find.text('Entendi'));
          await _advanceDialogs(tester);
        }
        if (endSession) {
          expect(find.text('Reconectar').hitTestable(), findsOneWidget);
          expect(finished, isFalse);
          expect(find.text('Salvando carrinho...'), findsNothing);
          await controller.finishPicking();
          expect(viewModel.saves, 1);
          await tester.tap(find.text('Reconectar'));
          socket.reconnected.complete();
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

Future<GoRouter> _createRouter(
  WidgetTester tester,
  TestSession socket,
  TestWarnings warnings, {
  ActiveSeparations? active,
  ValueNotifier<bool>? error,
}) async {
  final model = ServidorEmergenciaViewModel(service: warnings, socket: socket)..initialize();
  addTearDown(() async {
    model.dispose();
    await warnings.events.close();
  });
  final key = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: key,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Lista')),
      ),
      GoRoute(
        path: '/picking',
        builder: (_, _) => SeparationAccess(
          active: active ?? ActiveSeparations(),
          company: 1,
          document: 32,
          child: Scaffold(
            body: error == null
                ? const Text('Edição')
                : ValueListenableBuilder<bool>(
                    valueListenable: error,
                    builder: (_, failed, _) => failed ? const Center(child: Text('Erro')) : const Text('Edição'),
                  ),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: model,
      child: MaterialApp.router(
        routerConfig: router,
        builder: (_, child) => ServidorEmergenciaHost(navigatorKey: key, child: child!),
      ),
    ),
  );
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

class _Picking extends Fake with ChangeNotifier implements CardPickingViewModel {
  @override
  bool hasError = false;
  @override
  bool get isCartInSeparationStatus => !hasError;
  @override
  bool get isLoading => false;
  void reloadFailed() {
    hasError = true;
    notifyListeners();
  }

  _Picking(this.result);
  final _Outcome result;
  final reply = Completer<void>();
  bool isMonitoring = true;
  int saves = 0;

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
    saves++;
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

class _CartCoordinator extends Fake implements CartSeparationCoordinator {
  final reply = Completer<FinalizeCartOutcome>();
  @override
  Future<UserSystemModel?> getUserModel() async {
    final user = UserSystemModel.fromJson({'CodUsuario': operatorId, 'Ativo': 'S'});
    await initialRead?.future;
    return user;
  }

  int operatorId = 1;
  int saves = 0;
  Completer<void>? initialRead;
  @override
  CartAccessValidationResult validateAccess({
    required int? currentUserCode,
    required ExpeditionCartRouteInternshipConsultationModel cart,
    required UserSystemModel? userModel,
    required CartAccessType accessType,
  }) => const CartAccessValidationResult(canAccess: true);
  @override
  Future<FinalizeCartOutcome> finalizeCart(SaveSeparationCartParams params, {required ConfirmCartSave confirm}) {
    saves++;
    return reply.future;
  }
}

class _Carts extends Fake implements SeparationItemsViewModel {
  @override
  bool get cartsLoaded => true;
  @override
  bool get hasCartsData => carts.isNotEmpty;
  @override
  List<ExpeditionCartRouteInternshipConsultationModel> carts = [];

  bool exists = true;
  final reloaded = ValueNotifier(false);
  @override
  bool get isCancelling => false;
  @override
  bool isCartBeingCancelled(int cartId) => false;
  @override
  ExpeditionCartRouteInternshipConsultationModel? getCartSnapshot({
    required int codEmpresa,
    required int codCarrinhoPercurso,
    required String item,
  }) => exists ? _Picking(_Outcome.success).cart : null;
  @override
  Future<void> refresh() async {
    reloaded.value = true;
  }
}
