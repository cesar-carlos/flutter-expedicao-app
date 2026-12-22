import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:result_dart/result_dart.dart';

import 'package:data7_expedicao/core/constants/scan_failure_codes.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/l10n/app_localizations.dart';
import 'package:data7_expedicao/ui/screens/camera_barcode_scanner_screen.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class _Platform extends MobileScannerPlatform {
  @override
  Stream<BarcodeCapture?> get barcodesStream => const Stream.empty();
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) =>
      Completer<MobileScannerViewAttributes>().future;
  @override
  Future<void> dispose() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Widget buildCameraView() => const SizedBox();
}

void main() {
  for (final (noticeMode, detected) in [(true, false), (false, false), (true, true)]) {
    testWidgets(
      'should close the camera once after the covering route finishes (notice=$noticeMode, detected=$detected)',
      (t) async {
        final previous = MobileScannerPlatform.instance;
        MobileScannerPlatform.instance = _Platform();
        addTearDown(() {
          MobileScannerPlatform.instance = previous;
        });
        final nav = GlobalKey<NavigatorState>();
        await t.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: Text('Home')),
          ),
        );
        final result = nav.currentState!.push(
          MaterialPageRoute<Result<String>>(builder: (_) => const CameraBarcodeScannerScreen()),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        final finder = find.byType(CameraBarcodeScannerScreen);
        final camera = t.state(finder) as WidgetsBindingObserver;
        if (detected) {
          final detect = t.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!;
          detect(const BarcodeCapture(barcodes: [Barcode(rawValue: 'primeiro')]));
          detect(const BarcodeCapture(barcodes: [Barcode(rawValue: 'segundo')]));
        }
        final notice = DialogHandle();
        unawaited(notice.show(t.element(finder), (_) => const AlertDialog(title: Text('Aviso')), notice: noticeMode));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(notice.isShowing, isTrue);
        camera.didChangeAppLifecycleState(AppLifecycleState.inactive);
        camera.didChangeAppLifecycleState(AppLifecycleState.paused);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(notice.isShowing, isTrue);
        expect(finder, findsOneWidget);
        expect(t.takeException(), isNull);
        notice.close();
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
        expect(finder, findsNothing);
        expect(find.text('Home'), findsOneWidget);
        if (detected) {
          expect((await result)?.getOrNull(), 'primeiro');
        } else {
          expect(
            (await result)?.exceptionOrNull(),
            isA<DataFailure>().having((e) => e.code, 'code', ScanFailureCodes.cancelled),
          );
        }
        await t.pumpWidget(const SizedBox());
        await t.pump();
      },
    );
  }
}
