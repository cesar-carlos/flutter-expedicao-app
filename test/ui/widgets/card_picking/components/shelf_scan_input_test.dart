import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/components/shelf_scan_input.dart';

class _Audio extends Fake implements AudioService {
  final sounds = <String>[];
  @override
  Future<void> playError() async {
    sounds.add('error');
  }

  @override
  Future<void> playShelfScanSuccess() async {
    sounds.add('ok');
  }
}

void main() {
  testWidgets('should validate exact scan and case insensitive manual entry with one sound per result', (tester) async {
    final audio = _Audio();
    final input = ShelfScanInput(ShelfScanningService(), audio);
    final accepted = <String>[];
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Leitura'))));
    final context = tester.element(find.text('Leitura'));
    void validate(String text, {bool manual = false}) => input.validate(
      context,
      input: text,
      address: 'A-1.2',
      description: 'Prateleira A',
      manual: manual,
      onAccepted: accepted.add,
    );
    validate('a-1.2');
    await tester.pump();
    expect(find.text('Código de barras incorreto. Esperado: A-1.2'), findsOneWidget);
    input.readCode(' A-1.2\r\n', validate);
    validate(' prateleira a ', manual: true);
    validate('  ');
    expect(accepted, ['A-1.2', 'prateleira a']);
    expect(audio.sounds, ['error', 'ok', 'ok']);
  });
  testWidgets('should reject changed and blocked input when the scanner delay expires', (tester) async {
    final input = ShelfScanInput(ShelfScanningService(), _Audio());
    final controller = TextEditingController(text: 'A');
    addTearDown(controller.dispose);
    final accepted = <String>[];
    var enabled = true;
    const delay = Duration(milliseconds: 100);
    void schedule() =>
        input.schedule(controller: controller, delay: delay, canRead: () => enabled, onCode: accepted.add);
    schedule();
    controller.text = 'A-1';
    await tester.pump(delay);
    schedule();
    enabled = false;
    await tester.pump(delay);
    expect(accepted, isEmpty);
    enabled = true;
    schedule();
    await tester.pump(delay);
    expect(accepted, ['A-1']);
  });
}
