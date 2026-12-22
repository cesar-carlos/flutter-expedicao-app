import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/user_profile/photo_options_modal.dart';

class _Picker extends Fake implements ImagePicker {
  late final response = Completer<XFile?>();
  final calls = <ImageSource>[];
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) {
    calls.add(source);
    return response.future;
  }
}

void main() {
  late _Picker picker;
  late List<File?> changes;
  late bool active;
  setUp(() {
    picker = _Picker();
    changes = [];
    active = true;
  });
  Future<void> open(WidgetTester tester, {bool compact = false}) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Perfil'))));
    final context = tester.element(find.text('Perfil'));
    for (var i = 0; i < 2; i++) {
      unawaited(
        PhotoOptionsModal.show(
          context,
          allowRemove: !compact,
          compact: compact,
          picker: picker,
          valid: () => active,
          onChanged: changes.add,
        ),
      );
    }
    await tester.pumpAndSettle();
    expect(find.byType(PhotoOptionsModal), findsOneWidget);
  }

  testWidgets('should ignore a camera response after a profile change', (tester) async {
    await open(tester);
    await tester.tap(find.text('Tirar Foto'));
    await tester.pumpAndSettle();
    expect(picker.calls, [ImageSource.camera]);
    active = false;
    picker.response.complete(XFile('old.jpg'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
  });
  testWidgets('should apply gallery selection once in the compact registration sheet', (tester) async {
    await open(tester, compact: true);
    expect(find.byType(ListTile), findsNWidgets(2));
    await tester.tap(find.text('Galeria'));
    await tester.pumpAndSettle();
    expect(picker.calls, [ImageSource.gallery]);
    picker.response.complete(XFile('selected.jpg'));
    await tester.pumpAndSettle();
    expect(changes.single!.path, 'selected.jpg');
  });
  testWidgets('should only remove a photo on explicit removal, never on cancellation', (tester) async {
    await open(tester);
    await tester.tap(find.text('Escolher da Galeria'));
    await tester.pumpAndSettle();
    picker.response.complete(null);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await open(tester);
    await tester.tap(find.text('Remover Foto'));
    await tester.pumpAndSettle();
    expect(changes, [null]);
    expect(picker.calls, [ImageSource.gallery]);
  });
  testWidgets('should show friendly feedback on the parent after picker failure', (tester) async {
    await open(tester);
    await tester.tap(find.text('Tirar Foto'));
    await tester.pumpAndSettle();
    picker.response.completeError(StateError('raw details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não foi possível selecionar a foto'), findsOneWidget);
    expect(find.textContaining('raw details'), findsNothing);
    expect(changes, isEmpty);
  });
}
