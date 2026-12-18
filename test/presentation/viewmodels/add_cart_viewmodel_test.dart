import 'dart:async';

import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_consultation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/entity_type_model.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_success.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_usecase.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_success.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_usecase.dart';
import 'package:data7_expedicao/presentation/viewmodels/add_cart_viewmodel.dart';

class _FakeAddCartUseCase extends Fake implements AddCartUseCase {
  _FakeAddCartUseCase(this.result);

  final Result<AddCartSuccess> result;
  AddCartParams? lastParams;
  void Function()? onOpen;
  int calls = 0;

  @override
  Future<Result<AddCartSuccess>> call(AddCartParams params) async {
    lastParams = params;
    calls++;
    onOpen?.call();
    return result;
  }
}

class _FakeStartSeparationUseCase extends Fake implements StartSeparationUseCase {
  _FakeStartSeparationUseCase({this.success});

  final StartSeparationSuccess? success;

  @override
  Future<Result<StartSeparationSuccess>> call(params) async {
    final started = success;
    if (started == null) {
      throw StateError('startSeparation nao deveria ser chamado');
    }
    return Success(started);
  }
}

class _SilentAudioService extends Fake implements AudioService {
  @override
  Future<void> playBarcodeScan() async {}

  @override
  Future<void> playCartAddSuccess() async {}

  @override
  Future<void> playError() async {}
}

class _EmptyCartConsultation implements BasicConsultationRepository<ExpeditionCartConsultationModel> {
  @override
  Future<List<ExpeditionCartConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async => [];
}

class _SingleCartConsultation implements BasicConsultationRepository<ExpeditionCartConsultationModel> {
  _SingleCartConsultation(this.cart);

  final ExpeditionCartConsultationModel cart;

  @override
  Future<List<ExpeditionCartConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async => [cart];
}

class _SequencedCartConsultation implements BasicConsultationRepository<ExpeditionCartConsultationModel> {
  _SequencedCartConsultation(this.responses);

  final List<Future<List<ExpeditionCartConsultationModel>>> responses;
  int _callCount = 0;

  @override
  Future<List<ExpeditionCartConsultationModel>> selectConsultation(QueryBuilder queryBuilder) {
    final response = responses[_callCount];
    _callCount += 1;
    return response;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ExpeditionCartConsultationModel buildCart({
    required int codCarrinho,
    required String codigoBarras,
    ExpeditionCartSituation situacao = ExpeditionCartSituation.liberado,
  }) {
    return ExpeditionCartConsultationModel(
      codEmpresa: 1,
      codCarrinho: codCarrinho,
      descricaoCarrinho: 'Carrinho $codCarrinho',
      ativo: Situation.ativo,
      situacao: situacao,
      codigoBarras: codigoBarras,
    );
  }

  group('AddCartViewModel', () {
    testWidgets('consulta de bipagem anterior ao bloqueio não inicia inclusão após liberação', (tester) async {
      const row = {
        'CodEmpresa': 1,
        'CodSepararEstoque': 2,
        'Situacao': 'AGUARDANDO',
        'Bloqueado': false,
        'SegundosRestantes': 0,
      };
      final active = ActiveSeparations()
        ..enableLock((_, _) async => CancellationStatus.parse(row), (_, _) {}, (_, _) {});
      active.lock!.connection(true);
      locator.registerSingleton(active);
      addTearDown(() => locator.unregister<ActiveSeparations>());
      final delayed = Completer<List<ExpeditionCartConsultationModel>>();
      final cart = buildCart(codCarrinho: 10, codigoBarras: 'ABC');
      final add = _FakeAddCartUseCase(Failure(Exception('inesperado')));
      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: add,
        cartConsultationRepository: _SequencedCartConsultation([
          delayed.future,
          Future.value([cart]),
        ]),
        startSeparationUseCase: _FakeStartSeparationUseCase(),
        audioService: _SilentAudioService(),
      );
      addTearDown(vm.dispose);
      final scan = vm.scanBarcode('ABC');
      active.lock!.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
      await active.lock!.refresh(1, 2);
      delayed.complete([cart]);
      await scan;
      expect(vm.hasCartData, isFalse);
      expect(vm.isCountdownActive, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(add.lastParams, isNull);
      await vm.scanBarcode('ABC');
      expect(vm.isCountdownActive, isTrue);
      final seconds = <int>[];
      vm.addListener(() => seconds.add(vm.countdownSeconds));
      active.lock!.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
      expect(seconds.last, 0);
      expect(vm.scannedCart, isNull);
      await tester.pump(const Duration(seconds: 6));
      expect(vm.isCountdownActive, isFalse);
      expect(add.calls, 0);
    });

    test('should set error when scanBarcode finds no cart', () async {
      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: _FakeAddCartUseCase(Failure(Exception('not used'))),
        cartConsultationRepository: _EmptyCartConsultation(),
        startSeparationUseCase: _FakeStartSeparationUseCase(),
        audioService: _SilentAudioService(),
      );

      await vm.scanBarcode('unknown');

      expect(vm.hasError, isTrue);
      expect(vm.errorMessage, contains('encontrado'));
      expect(vm.hasCartData, isFalse);
    });

    _FakeStartSeparationUseCase startedSeparation() {
      final startedRoute = ExpeditionCartRouteModel(
        codEmpresa: 1,
        codCarrinhoPercurso: 88,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 2,
        situacao: ExpeditionCartSituation.emSeparacao,
        dataInicio: DateTime(2026, 1, 1),
        horaInicio: '10:00:00',
      );
      return _FakeStartSeparationUseCase(
        success: StartSeparationSuccess(
          createdCartRoute: startedRoute,
          updatedSeparation: SeparateModel(
            codEmpresa: 1,
            codSepararEstoque: 2,
            origem: ExpeditionOrigem.separacaoEstoque,
            codOrigem: 2,
            codTipoOperacaoExpedicao: 1,
            tipoEntidade: EntityType.cliente,
            codEntidade: 1,
            nomeEntidade: 'Cliente',
            situacao: ExpeditionSituation.separando,
            data: DateTime(2026, 1, 1),
            hora: '10:00:00',
            codPrioridade: 1,
          ),
        ),
      );
    }

    for (final confirmed in [true, false]) {
      test('resposta de abertura durante bloqueio orienta sem navegar nem reenviar, confirmada: $confirmed', () async {
        const row = {
          'CodEmpresa': 1,
          'CodSepararEstoque': 2,
          'Situacao': 'SEPARANDO',
          'Bloqueado': false,
          'SegundosRestantes': 0,
        };
        final active = ActiveSeparations()
          ..enableLock((_, _) async => CancellationStatus.parse(row), (_, _) {}, (_, _) {});
        final lock = active.lock!..connection(true);
        locator.registerSingleton(active);
        addTearDown(() => locator.unregister<ActiveSeparations>());
        final scannedCart = buildCart(codCarrinho: 10, codigoBarras: 'ABC123');
        final addCartUseCase = _FakeAddCartUseCase(
          confirmed
              ? Success(AddCartSuccess(addedCart: scannedCart, message: 'ok', codCarrinhoPercurso: 88))
              : Failure(Exception("timeout")),
        );
        final startSeparationUseCase = startedSeparation();
        final vm = AddCartViewModel(
          codEmpresa: 1,
          codSepararEstoque: 2,
          addCartUseCase: addCartUseCase,
          cartConsultationRepository: _SingleCartConsultation(scannedCart),
          startSeparationUseCase: startSeparationUseCase,
          audioService: _SilentAudioService(),
        );

        addTearDown(vm.dispose);
        addCartUseCase.onOpen = () =>
            lock.receive(CancellationStatus.parse({...row, 'Bloqueado': true, 'SegundosRestantes': 10}));
        await vm.scanBarcode('ABC123');
        expect(await vm.addCartToSeparation(), isFalse);
        expect(vm.successCounter, 0);
        expect(vm.lastAddSuccess != null, confirmed);
        expect(vm.reviewRequired, isTrue);
        await lock.refresh(1, 2);
        expect(vm.errorMessage, contains(confirmed ? 'aberto no percurso 88' : 'sem confirmação'));
        expect(vm.isCountdownActive, isFalse);
        await vm.scanBarcode('ABC123');
        expect(vm.hasCartData, isFalse);
        expect(await vm.addCartToSeparation(), isFalse);
        expect(addCartUseCase.calls, 1);
      });
    }

    test('should pass started route code to addCart after creating the percurso', () async {
      final scannedCart = buildCart(codCarrinho: 10, codigoBarras: 'ABC123');
      final addCartUseCase = _FakeAddCartUseCase(
        Success(AddCartSuccess(addedCart: scannedCart, message: 'ok', codCarrinhoPercurso: 88)),
      );
      final startSeparationUseCase = startedSeparation();
      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: addCartUseCase,
        cartConsultationRepository: _SingleCartConsultation(scannedCart),
        startSeparationUseCase: startSeparationUseCase,
        audioService: _SilentAudioService(),
      );

      await vm.scanBarcode('ABC123');
      final added = await vm.addCartToSeparation();

      expect(added, isTrue);
      expect(addCartUseCase.lastParams?.codCarrinhoPercurso, equals(88));
    });

    test('should store lastAddSuccess when addCartToSeparation succeeds', () async {
      final scannedCart = buildCart(codCarrinho: 10, codigoBarras: 'ABC123');
      final addCartUseCase = _FakeAddCartUseCase(
        Success(AddCartSuccess(addedCart: scannedCart, message: 'ok', codCarrinhoPercurso: 20)),
      );
      final existingRoute = ExpeditionCartRouteModel(
        codEmpresa: 1,
        codCarrinhoPercurso: 20,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: 2,
        situacao: ExpeditionCartSituation.emSeparacao,
        dataInicio: DateTime(2026, 1, 1),
        horaInicio: '10:00:00',
      );

      final startSeparationUseCase = _FakeStartSeparationUseCase(
        success: StartSeparationSuccess(
          createdCartRoute: existingRoute,
          updatedSeparation: SeparateModel(
            codEmpresa: 1,
            codSepararEstoque: 2,
            origem: ExpeditionOrigem.separacaoEstoque,
            codOrigem: 2,
            codTipoOperacaoExpedicao: 1,
            tipoEntidade: EntityType.cliente,
            codEntidade: 1,
            nomeEntidade: 'Cliente',
            situacao: ExpeditionSituation.separando,
            data: DateTime(2026, 1, 1),
            hora: '10:00:00',
            codPrioridade: 1,
          ),
        ),
      );

      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: addCartUseCase,
        cartConsultationRepository: _SingleCartConsultation(scannedCart),
        startSeparationUseCase: startSeparationUseCase,
        audioService: _SilentAudioService(),
      );

      await vm.scanBarcode('ABC123');
      final added = await vm.addCartToSeparation();

      expect(added, isTrue);
      expect(vm.lastAddSuccess, isNotNull);
      expect(vm.lastAddSuccess!.addedCart.codCarrinho, equals(10));
      expect(vm.lastAddSuccess!.codCarrinhoPercurso, equals(20));
      expect(await vm.addCartToSeparation(), isFalse);
      expect(vm.successCounter, 1);
    });

    test('should clear stale cart data and stop countdown while a new scan is in progress', () async {
      final firstCart = buildCart(codCarrinho: 10, codigoBarras: 'ABC123');
      final secondCart = buildCart(codCarrinho: 11, codigoBarras: 'XYZ999');
      final secondScanCompleter = Completer<List<ExpeditionCartConsultationModel>>();
      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: _FakeAddCartUseCase(Failure(Exception('not used'))),
        cartConsultationRepository: _SequencedCartConsultation([
          Future<List<ExpeditionCartConsultationModel>>.value([firstCart]),
          secondScanCompleter.future,
        ]),
        startSeparationUseCase: _FakeStartSeparationUseCase(),
        audioService: _SilentAudioService(),
      );

      await vm.scanBarcode('ABC123');
      expect(vm.scannedCart?.codCarrinho, equals(10));
      expect(vm.isCountdownActive, isTrue);

      final pendingScan = vm.scanBarcode('XYZ999');
      await Future<void>.delayed(Duration.zero);

      expect(vm.isScanning, isTrue);
      expect(vm.hasCartData, isFalse);
      expect(vm.scannedCart, isNull);
      expect(vm.isCountdownActive, isFalse);

      secondScanCompleter.complete([secondCart]);
      await pendingScan;

      expect(vm.isScanning, isFalse);
      expect(vm.scannedCart?.codCarrinho, equals(11));
      expect(vm.isCountdownActive, isTrue);
    });

    test('should complete a pending scan safely after dispose', () async {
      final scanCompleter = Completer<List<ExpeditionCartConsultationModel>>();
      final vm = AddCartViewModel(
        codEmpresa: 1,
        codSepararEstoque: 2,
        addCartUseCase: _FakeAddCartUseCase(Failure(Exception('not used'))),
        cartConsultationRepository: _SequencedCartConsultation([scanCompleter.future]),
        startSeparationUseCase: _FakeStartSeparationUseCase(),
        audioService: _SilentAudioService(),
      );

      final pendingScan = vm.scanBarcode('ABC123');
      await Future<void>.delayed(Duration.zero);

      vm.dispose();
      scanCompleter.complete([buildCart(codCarrinho: 10, codigoBarras: 'ABC123')]);

      await expectLater(pendingScan, completes);
    });
  });
}
