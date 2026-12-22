import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/core/services/shelf_scanning_service.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/feedback/action_feedback.dart';

class ShelfScanInput {
  const ShelfScanInput(this.service, this.audio);
  final ShelfScanningService service;
  final AudioService audio;

  void readCode(String code, ValueChanged<String> onCode) {
    final cleaned = service.cleanScannedAddress(code);
    if (cleaned.isNotEmpty) onCode(cleaned);
  }

  Timer? schedule({
    required TextEditingController controller,
    required Duration delay,
    required bool Function() canRead,
    required ValueChanged<String> onCode,
  }) {
    final text = controller.text.trim();
    if (RegExp(r'[\n\r\t]').hasMatch(text)) {
      readCode(text, onCode);
      return null;
    }
    return Timer(delay, () {
      if (canRead() && controller.text.trim() == text) onCode(text);
    });
  }

  void validate(
    BuildContext context, {
    required String input,
    required String address,
    required String description,
    required bool manual,
    required ValueChanged<String> onAccepted,
  }) {
    final value = input.trim();
    if (value.isEmpty) return;
    final valid = service.validateScannedAddress(
      scannedAddress: value,
      expectedAddress: address,
      expectedAddressDescription: description,
      isManualMode: manual,
    );
    if (valid) {
      onAccepted(value);
    } else {
      ScaffoldMessenger.of(context).showFailure(
        manual ? 'Endereço incorreto. Esperado: $description' : 'Código de barras incorreto. Esperado: $address',
      );
    }
    unawaited(_play(valid));
  }

  Future<void> _play(bool valid) async {
    try {
      if (valid) {
        await audio.playShelfScanSuccess();
      } else {
        await audio.playError();
      }
    } catch (e, stack) {
      AppLogger.warning('Falha ao reproduzir som da prateleira', tag: 'ShelfScanInput', error: e, stackTrace: stack);
    }
  }
}
