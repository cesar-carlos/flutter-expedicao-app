import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/servidor_emergencia_aviso_model.dart';
import 'package:data7_expedicao/domain/services/i_servidor_emergencia_service.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';

class TestWarnings implements IServidorEmergenciaService {
  final events = StreamController<ServidorEmergenciaAvisoModel>.broadcast();
  @override
  Stream<ServidorEmergenciaAvisoModel> get avisos => events.stream;
  @override
  ServidorEmergenciaAvisoModel? lastAviso;
  @override
  void start() {}
  @override
  void stop() {}

  void send(String message) {
    final warning = ServidorEmergenciaAvisoModel(
      nivel: 'urgente',
      codigo: 'teste',
      mensagem: message,
      acao: 'nenhuma',
      prazoMs: 0,
    );
    lastAviso = warning;
    events.add(warning);
  }
}

class TestSession extends Fake implements ISocketConnectionPort {
  bool failNext = false;
  @override
  bool isConnected = true;
  @override
  bool get isTrafficPaused => isSessionEndedByServer;
  final reconnected = Completer<void>();
  int attempts = 0;
  VoidCallback? _listener;
  @override
  bool isSessionEndedByServer = false;
  @override
  void addListener(VoidCallback listener) => _listener = listener;
  @override
  void removeListener(VoidCallback listener) => _listener = null;

  void endSession() {
    isConnected = false;
    isSessionEndedByServer = true;
    _listener?.call();
  }

  @override
  Future<void> reconnectAfterServerEnd() async {
    attempts++;
    isSessionEndedByServer = false;
    _listener?.call();
    if (failNext) {
      failNext = false;
      throw StateError('Sem conexão');
    }
    await reconnected.future;
    isConnected = true;
    _listener?.call();
  }
}
