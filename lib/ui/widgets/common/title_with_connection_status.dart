import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';

class TitleWithConnectionStatus extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final Widget Function(BuildContext context, SocketConnectionState connectionState)? titleBuilder;
  final Widget Function(BuildContext context)? dynamicTitleBuilder;

  const TitleWithConnectionStatus({
    super.key,
    this.title,
    this.titleWidget,
    this.titleBuilder,
    this.dynamicTitleBuilder,
  }) : assert(
         (title != null && titleWidget == null && titleBuilder == null && dynamicTitleBuilder == null) ||
             (title == null && titleWidget != null && titleBuilder == null && dynamicTitleBuilder == null) ||
             (title == null && titleWidget == null && titleBuilder != null && dynamicTitleBuilder == null) ||
             (title == null && titleWidget == null && titleBuilder == null && dynamicTitleBuilder != null),
         'Must provide exactly one of: title, titleWidget, titleBuilder, or dynamicTitleBuilder',
       );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Consumer<SocketViewModel>(
      builder: (context, socketViewModel, child) {
        final connectionState = socketViewModel.connectionState;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTitle(context, theme, connectionState),
            _buildConnectionStatus(theme, connectionState, socketViewModel.isSessionEndedByServer),
          ],
        );
      },
    );
  }

  Widget _buildTitle(BuildContext context, ThemeData theme, SocketConnectionState connectionState) {
    if (titleBuilder != null) {
      return titleBuilder!(context, connectionState);
    }

    if (dynamicTitleBuilder != null) {
      return dynamicTitleBuilder!(context);
    }

    if (titleWidget != null) {
      return titleWidget!;
    }

    return Text(
      title!,
      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.onPrimary),
    );
  }

  Widget _buildConnectionStatus(ThemeData theme, SocketConnectionState connectionState, bool sessionEndedByServer) {
    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (sessionEndedByServer) {
      statusColor = AppColors.error;
      statusText = 'Sessão encerrada';
      statusIcon = Icons.link_off;
    } else {
      switch (connectionState) {
        case SocketConnectionState.connected:
          statusColor = AppColors.success;
          statusText = 'Conectado';
          statusIcon = Icons.wifi;
          break;
        case SocketConnectionState.connecting:
        case SocketConnectionState.reconnecting:
          statusColor = AppColors.warning;
          statusText = 'Conectando...';
          statusIcon = Icons.wifi_find;
          break;
        case SocketConnectionState.disconnected:
          statusColor = AppColors.grey;
          statusText = 'Desconectado';
          statusIcon = Icons.wifi_off;
          break;
        case SocketConnectionState.error:
          statusColor = AppColors.error;
          statusText = 'Erro de Conexão';
          statusIcon = Icons.error_outline;
          break;
      }
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(top: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon, size: 12, color: statusColor),
          const SizedBox(width: 4),
          Text(
            statusText,
            style: theme.textTheme.labelSmall?.copyWith(color: statusColor, fontWeight: FontWeight.w600, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
