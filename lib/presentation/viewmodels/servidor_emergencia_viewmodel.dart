import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/domain/models/servidor_emergencia_aviso_model.dart';
import 'package:data7_expedicao/domain/services/i_servidor_emergencia_service.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';

class ServidorEmergenciaViewModel extends ChangeNotifier {
  final IServidorEmergenciaService _service;
  final ISocketConnectionPort _socket;

  StreamSubscription<ServidorEmergenciaAvisoModel>? _avisoSubscription;
  VoidCallback? _socketListener;
  final _avisos = Queue<ServidorEmergenciaAvisoModel>();
  bool _awaitingConnection = false;
  bool _initialized = false;

  ServidorEmergenciaViewModel({required IServidorEmergenciaService service, required ISocketConnectionPort socket})
    : _service = service,
      _socket = socket;

  ServidorEmergenciaAvisoModel? get lastAviso => _service.lastAviso ?? _avisos.lastOrNull;

  ServidorEmergenciaAvisoModel? get pendingAviso => _avisos.firstOrNull;

  bool get isSessionEndedByServer => _awaitingConnection || _socket.isSessionEndedByServer;

  void _onConnectionChanged() {
    // O socket libera o tráfego antes de iniciar a tentativa de conexão.
    if (_socket.isSessionEndedByServer) {
      _awaitingConnection = true;
    } else if (_awaitingConnection && _socket.isConnected && !_socket.isTrafficPaused) {
      _awaitingConnection = false;
    }
    notifyListeners();
  }

  void initialize() {
    if (_initialized) {
      return;
    }
    _initialized = true;
    _service.start();
    _avisoSubscription = _service.avisos.listen(_onAviso);
    _awaitingConnection = _socket.isSessionEndedByServer;
    _socketListener = _onConnectionChanged;
    _socket.addListener(_socketListener!);
  }

  void consumePendingAviso() {
    if (_avisos.isEmpty) return;
    _avisos.removeFirst();
    notifyListeners();
  }

  Future<void> reconnectAfterServerEnd() {
    return _socket.reconnectAfterServerEnd();
  }

  void _onAviso(ServidorEmergenciaAvisoModel aviso) {
    final imediato = aviso.vaiDesconectar && aviso.prazoMs <= 0;
    if (imediato) {
      notifyListeners();
      return;
    }
    if (aviso.mensagem.trim().isEmpty && !aviso.vaiDesconectar) {
      return;
    }
    _avisos.addLast(aviso);
    notifyListeners();
  }

  @override
  void dispose() {
    _avisoSubscription?.cancel();
    if (_socketListener != null) {
      _socket.removeListener(_socketListener!);
    }
    super.dispose();
  }
}
