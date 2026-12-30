import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/services/barcode_broadcast_service.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/picking_state.dart';
import 'package:data7_expedicao/domain/models/scanner_input_mode.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/l10n/app_localizations.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/config_viewmodel.dart';
import 'package:data7_expedicao/presentation/viewmodels/servidor_emergencia_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/shelf_scanning_modal_v2.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/picking_card_scan.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/widgets/barcode_scanner_card.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/servidor_emergencia_host.dart';

import '../../common/emergency_fakes.dart';

void main() {
  late _FakeCardPickingViewModel viewModel;
  late _FakeBroadcastService broadcastService;
  late _FakeAudioService audioService;

  setUp(() {
    viewModel = _FakeCardPickingViewModel();
    broadcastService = _FakeBroadcastService();
    audioService = _FakeAudioService();
  });

  tearDown(() async {
    await broadcastService.dispose();
    await locator.popScope();
  });

  for (final broadcast in [false, true]) {
    testWidgets('retoma o scanner após avisos, reconexão e releitura (broadcast=$broadcast)', (tester) async {
      _setupLocator(
        config: ApiConfig(
          apiUrl: 'localhost',
          apiPort: 3001,
          scannerInputMode: broadcast ? ScannerInputMode.broadcast : ScannerInputMode.focus,
          broadcastAction: 'scan',
          broadcastExtraKey: 'data',
        ),
        broadcastService: broadcastService,
        audioService: audioService,
      );
      final socket = TestSession();
      final warnings = TestWarnings();
      final model = ServidorEmergenciaViewModel(service: warnings, socket: socket)..initialize();
      final key = GlobalKey<NavigatorState>();
      addTearDown(() async {
        model.dispose();
        await warnings.events.close();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: model),
            ChangeNotifierProvider<CardPickingViewModel>.value(value: viewModel),
          ],
          child: MaterialApp(
            navigatorKey: key,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => ServidorEmergenciaHost(navigatorKey: key, child: child!),
            home: Scaffold(
              body: PickingCardScan(
                cart: ExpeditionCartRouteInternshipConsultationModel.fromJson({
                  'CodCarrinho': 3,
                  'Origem': 'SE',
                  'Situacao': 'SEPARANDO',
                }),
                viewModel: viewModel,
              ),
            ),
          ),
        ),
      );
      TextField field() => tester.widget<TextField>(
        find.descendant(of: find.byType(BarcodeScannerCard), matching: find.byType(TextField)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      warnings.send('Primeiro');
      warnings.send('Segundo');
      await tester.pumpAndSettle();
      for (final message in ['Primeiro', 'Segundo']) {
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(message).hitTestable(), findsOneWidget);
        expect(field().enabled, isFalse);
        expect(field().focusNode!.hasFocus, isFalse);
        await tester.tap(find.text('Entendi'));
        await tester.pumpAndSettle();
      }
      await tester.pump(const Duration(milliseconds: 100));
      socket.endSession();
      viewModel.invalidate(true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reconectar'));
      await tester.pumpAndSettle();
      expect(field().enabled, isFalse);
      socket.reconnected.complete();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(field().enabled, isFalse);
      if (broadcast) broadcastService.failures = 1;
      viewModel.verify();
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(field().enabled, isTrue);
      if (broadcast) {
        expect(broadcastService.starts, 2);
        expect(broadcastService.active, isTrue);
      } else {
        expect(field().focusNode!.hasFocus, isTrue);
      }
      warnings.send('Terceiro');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));
      warnings.send('Durante a retomada');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(field().enabled, isFalse);
      expect(field().focusNode!.hasFocus, isFalse);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(
        field().enabled,
        isTrue,
        reason: 'assinaturas ${broadcastService.starts} ativa ${broadcastService.active}',
      );
      expect(broadcast ? broadcastService.active : field().focusNode!.hasFocus, isTrue);
      if (broadcast) {
        expect(broadcastService.starts, 2);
        broadcastService.failures = 1;
        broadcastService.failStream();
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(field().enabled, isFalse);
        await tester.pump(const Duration(seconds: 12));
        await tester.pumpAndSettle();
        expect(find.text('Scanner indisponível'), findsOneWidget);
        await tester.tap(find.text('Tentar novamente'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(field().enabled, isTrue);
        expect(broadcastService.active, isTrue);
        broadcastService.failures = 1;
        broadcastService.failStream();
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(field().enabled, isFalse);
        await tester.tap(find.byTooltip('Usar Teclado'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(field().enabled, isTrue);
        expect(find.text('Tentar novamente'), findsNothing);
        expect(broadcastService.active, isFalse);
        broadcastService.emit('654321');
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(ShelfScanningModalV2), findsNothing);
        field().controller!.text = '001234';
        warnings.send('Durante a digitação');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entendi'));
        await tester.pumpAndSettle();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(broadcastService.active, isFalse);
        expect(field().enabled, isTrue);
        expect(field().controller!.text, '001234');
        await tester.tap(find.byTooltip('Usar Scanner'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(broadcastService.active, isTrue);
        broadcastService.emit('123456');
        await tester.pump();
        // StreamSubscription.cancel pode completar fora do relógio simulado do widget.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(find.byType(ShelfScanningModalV2), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
      } else {
        await tester.tap(find.byTooltip('Usar Teclado'));
        await tester.pumpAndSettle();
        field().controller!.text = '0099';
        warnings.send('Pausa');
        warnings.send('Pausa seguinte');
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.text('Entendi'));
          await tester.pumpAndSettle();
        }
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(find.byTooltip('Usar Scanner'), findsOneWidget);
        expect(field().controller!.text, '0099');
        warnings.send('Troca de operador');
        await tester.pumpAndSettle();
        viewModel.sameOperator = false;
        await tester.tap(find.text('Entendi'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(field().enabled, isFalse);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final disconnect in [true, false]) {
    testWidgets('descarta endereço obsoleto sem fechar aviso (desconexão=$disconnect)', (tester) async {
      _setupLocator(
        config: const ApiConfig(apiUrl: 'localhost', apiPort: 3001),
        broadcastService: broadcastService,
        audioService: audioService,
      );
      await _pumpDialog(tester, viewModel);
      await tester.enterText(find.byType(TextField), '01-A-2');
      final notice = DialogHandle();
      unawaited(
        notice.show(
          tester.element(find.byType(TextField)),
          (_) => const AlertDialog(title: Text('Aviso')),
          notice: true,
        ),
      );
      viewModel.invalidate(disconnect);
      await tester.pumpAndSettle();
      expect(find.byType(ShelfScanningModalV2), findsNothing);
      expect(find.text('Aviso').hitTestable(), findsOneWidget);
      expect(viewModel.lastScannedAddress, isNull);
      notice.close();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('preserva hifen no scan por foco', (tester) async {
    _setupLocator(
      config: const ApiConfig(apiUrl: 'localhost', apiPort: 3001, scannerInputMode: ScannerInputMode.focus),
      broadcastService: broadcastService,
      audioService: audioService,
    );

    await _pumpDialog(tester, viewModel);

    await tester.enterText(find.byType(TextField), '01-A-2');
    await tester.pump(const Duration(milliseconds: 500));

    expect(viewModel.lastScannedAddress, equals('01-A-2'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('ignora broadcast e validação pendente sob aviso e aceita nova leitura após fechar', (tester) async {
    _setupLocator(
      config: const ApiConfig(
        apiUrl: 'localhost',
        apiPort: 3001,
        scannerInputMode: ScannerInputMode.broadcast,
        broadcastAction: 'com.scanner.BARCODE',
        broadcastExtraKey: 'data',
      ),
      broadcastService: broadcastService,
      audioService: audioService,
    );

    await _pumpDialog(tester, viewModel);
    await tester.pump(const Duration(milliseconds: 300));

    broadcastService.emit('01-A-2');
    await tester.pump();
    final notice = DialogHandle();
    unawaited(
      notice.show(
        tester.element(find.byType(TextField)),
        (_) => const AlertDialog(title: Text('Sessão encerrada')),
        notice: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(viewModel.lastScannedAddress, isNull);
    broadcastService.emit('01-A-2');
    await tester.pump(const Duration(milliseconds: 500));
    expect(viewModel.lastScannedAddress, isNull);
    notice.close();
    await tester.pumpAndSettle();
    broadcastService.emit('01-A-2');
    await tester.pump(const Duration(milliseconds: 500));
    expect(viewModel.lastScannedAddress, '01-A-2');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('descarta prateleira ao mudar operador entre avisos consecutivos', (tester) async {
    _setupLocator(
      config: const ApiConfig(
        apiUrl: 'localhost',
        apiPort: 3001,
        scannerInputMode: ScannerInputMode.broadcast,
        broadcastAction: 'scan',
        broadcastExtraKey: 'data',
      ),
      broadcastService: broadcastService,
      audioService: audioService,
    );
    await _pumpDialog(tester, viewModel);
    await tester.pump(const Duration(milliseconds: 400));
    expect(broadcastService.active, isTrue);
    final context = tester.element(find.byType(TextField));
    final first = DialogHandle();
    final second = DialogHandle();
    unawaited(first.show(context, (_) => const AlertDialog(title: Text('Primeiro')), notice: true));
    await tester.pumpAndSettle();
    viewModel.sameOperator = false;
    first.close();
    unawaited(second.show(context, (_) => const AlertDialog(title: Text('Segundo')), notice: true));
    await tester.pumpAndSettle();
    expect(find.text('Segundo').hitTestable(), findsOneWidget);
    second.close();
    await tester.pumpAndSettle();
    broadcastService.emit('01-A-2');
    await tester.pump(const Duration(seconds: 1));
    expect(viewModel.lastScannedAddress, isNull);
    expect(find.byType(ShelfScanningModalV2), findsNothing);
  });

  for (final broadcast in [true, false]) {
    testWidgets('retoma prateleira após aviso e releitura em andamento (broadcast=$broadcast)', (tester) async {
      _setupLocator(
        config: ApiConfig(
          apiUrl: 'localhost',
          apiPort: 3001,
          scannerInputMode: broadcast ? ScannerInputMode.broadcast : ScannerInputMode.focus,
          broadcastAction: 'scan',
          broadcastExtraKey: 'data',
        ),
        broadcastService: broadcastService,
        audioService: audioService,
      );
      viewModel.isRevalidatingCart = true;
      viewModel.isCartInSeparationStatus = false;
      await _pumpDialog(tester, viewModel);
      final notice = DialogHandle();
      unawaited(
        notice.show(
          tester.element(find.byType(TextField)),
          (_) => const AlertDialog(title: Text('Aviso')),
          notice: true,
        ),
      );
      await tester.pumpAndSettle();
      notice.close();
      await tester.pumpAndSettle();
      expect(broadcastService.active, isFalse);
      viewModel.isRevalidatingCart = false;
      viewModel.verify();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      if (broadcast) {
        expect(broadcastService.active, isTrue);
        broadcastService.emit('01-A-2');
      } else {
        expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
        await tester.enterText(find.byType(TextField), '01-A-2');
      }
      await tester.pump(const Duration(seconds: 1));
      expect(viewModel.lastScannedAddress, '01-A-2');
      await tester.pumpAndSettle();
    });
  }

  for (final failures in [1, 2]) {
    testWidgets('recupera a prateleira após $failures falhas de broadcast', (tester) async {
      _setupLocator(
        config: const ApiConfig(
          apiUrl: 'localhost',
          apiPort: 3001,
          scannerInputMode: ScannerInputMode.broadcast,
          broadcastAction: 'scan',
          broadcastExtraKey: 'data',
        ),
        broadcastService: broadcastService,
        audioService: audioService,
      );
      broadcastService.failures = failures;
      await _pumpDialog(tester, viewModel);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(broadcastService.starts, 2);
      if (failures == 2) {
        expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
        expect(find.textContaining('Scanner indisponível'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.keyboard));
        await tester.pumpAndSettle();
      }
      expect(broadcastService.active, isTrue);
      broadcastService.emit('01-A-2');
      await tester.pump(const Duration(milliseconds: 500));
      expect(viewModel.lastScannedAddress, '01-A-2');
      await tester.pumpAndSettle();
    });
  }

  testWidgets('trocar para teclado descarta leitura de prateleira pendente e preserva digitação', (tester) async {
    _setupLocator(
      config: const ApiConfig(
        apiUrl: 'localhost',
        apiPort: 3001,
        scannerInputMode: ScannerInputMode.broadcast,
        broadcastAction: 'scan',
        broadcastExtraKey: 'data',
      ),
      broadcastService: broadcastService,
      audioService: audioService,
    );
    await _pumpDialog(tester, viewModel);
    broadcastService.emit('Prateleira 01-A-2');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.qr_code_scanner).last);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byIcon(Icons.keyboard), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Prat');
    await tester.pump(const Duration(seconds: 1));
    expect(viewModel.lastScannedAddress, isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Prat');
    await tester.pumpAndSettle();
  });

  testWidgets('preserva hifen no scan por broadcast', (tester) async {
    _setupLocator(
      config: const ApiConfig(
        apiUrl: 'localhost',
        apiPort: 3001,
        scannerInputMode: ScannerInputMode.broadcast,
        broadcastAction: 'com.scanner.BARCODE',
        broadcastExtraKey: 'data',
      ),
      broadcastService: broadcastService,
      audioService: audioService,
    );

    await _pumpDialog(tester, viewModel);
    await tester.pump(const Duration(milliseconds: 300));

    broadcastService.emit('01-A-2\n');
    await tester.pump(const Duration(milliseconds: 500));

    expect(viewModel.lastScannedAddress, equals('01-A-2'));
    await tester.pump(const Duration(seconds: 1));
  });
}

void _setupLocator({
  required ApiConfig config,
  required _FakeBroadcastService broadcastService,
  required AudioService audioService,
}) {
  locator.pushNewScope(
    init: (GetIt scope) {
      scope.registerSingleton<ShelfScanningService>(ShelfScanningService());
      scope.registerSingleton<AudioService>(audioService);
      scope.registerSingleton<BarcodeBroadcastService>(broadcastService);
      scope.registerSingleton<ConfigViewModel>(_FakeConfigViewModel(config));
    },
  );
}

Future<void> _pumpDialog(WidgetTester tester, CardPickingViewModel viewModel) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          return Scaffold(
            body: ElevatedButton(
              onPressed: () {
                unawaited(
                  showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => ShelfScanningModalV2(
                      expectedItem: '00001',
                      expectedAddress: '01-A-2',
                      expectedAddressDescription: 'Prateleira 01-A-2',
                      viewModel: viewModel,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          );
        },
      ),
    ),
  );

  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

class _FakeCardPickingViewModel extends Fake with ChangeNotifier implements CardPickingViewModel {
  @override
  bool isCartInSeparationStatus = true;
  @override
  bool isRevalidatingCart = false;
  bool sameOperator = true;
  @override
  Future<bool> verifyOperator() async {
    if (!sameOperator) invalidate(true);
    return sameOperator;
  }

  void verify() {
    isCartInSeparationStatus = true;
    notifyListeners();
  }

  @override
  Stream<OperationError> get operationErrors => const Stream.empty();
  @override
  bool get isShortageScreenOpen => false;
  @override
  bool get isLoading => false;
  @override
  bool get isSavingCart => false;
  @override
  List<SeparateItemConsultationModel> get items => [nextItem!];
  @override
  SeparateItemConsultationModel? shouldShowInitialShelfScan() => null;
  @override
  int get completedItems => 0;
  @override
  int get totalItems => 1;
  @override
  UserSystemModel? get userModel => null;
  @override
  PickingState get pickingState => const PickingState({});
  @override
  bool get hasItemsForUserSector => true;
  @override
  StockShortageQuantity get maxQuantityForNextItem => StockShortageQuantity.one;
  @override
  num getPickedQuantity(String itemId) => 0;
  @override
  StockShortageQuantity picked(String itemId) => StockShortageQuantity.zero;
  @override
  SeparateItemConsultationModel? nextItem = SeparateItemConsultationModel.fromJson({
    'Item': '00001',
    'Endereco': '01-A-2',
    'EnderecoDescricao': 'Prateleira 01-A-2',
  });
  @override
  bool shouldScanShelf(SeparateItemConsultationModel nextItem) => true;

  void invalidate(bool disconnect) {
    if (disconnect) {
      isCartInSeparationStatus = false;
    } else {
      nextItem = SeparateItemConsultationModel.fromJson({'Item': '00002', 'Endereco': '02-B'});
    }
    notifyListeners();
  }

  @override
  String? lastScannedAddress;

  @override
  void updateScannedAddress(String address) {
    lastScannedAddress = address;
  }
}

class _FakeAudioService extends Fake implements AudioService {
  @override
  Future<void> playShelfScanSuccess() async {}

  @override
  Future<void> playError() async {}
}

class _FakeConfigViewModel extends Fake implements ConfigViewModel {
  _FakeConfigViewModel(this._config);

  final ApiConfig _config;

  @override
  ApiConfig get currentConfig => _config;

  @override
  void loadConfigSilent() {}
}

class _FakeBroadcastService implements BarcodeBroadcastService {
  int failures = 0;
  int starts = 0;
  bool get active => _controller.hasListener;
  final StreamController<String> _controller = StreamController<String>.broadcast();

  @override
  Stream<String> listen({required String action, required String extraKey}) {
    starts++;
    if (failures > 0) {
      failures--;
      throw StateError('Falha ao iniciar o broadcast');
    }
    return _controller.stream;
  }

  void failStream() => _controller.addError(StateError('Canal interrompido'));

  void emit(String code) {
    _controller.add(code);
  }

  Future<void> dispose() async {
    await _controller.close();
  }
}
