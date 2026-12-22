import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';

extension ConnectionStatus on SocketViewModel {
  bool get isConnecting =>
      connectionState == SocketConnectionState.connecting || connectionState == SocketConnectionState.reconnecting;

  IconData get statusIcon => isSessionEndedByServer
      ? Icons.link_off
      : switch (connectionState) {
          SocketConnectionState.connected => Icons.wifi,
          SocketConnectionState.connecting || SocketConnectionState.reconnecting => Icons.wifi_find,
          SocketConnectionState.disconnected => Icons.wifi_off,
          SocketConnectionState.error => Icons.error_outline,
        };

  Color get statusColor => isSessionEndedByServer || connectionState == SocketConnectionState.error
      ? AppColors.error
      : Color(connectionStateColor);
}
