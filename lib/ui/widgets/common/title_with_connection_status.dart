import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/connection_status.dart';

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
            Flexible(
              child: DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: _buildTitle(context, theme, connectionState),
              ),
            ),
            _buildConnectionStatus(theme, socketViewModel),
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

  Widget _buildConnectionStatus(ThemeData theme, SocketViewModel socketViewModel) {
    final statusColor = socketViewModel.statusColor;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(top: 2),
      child: Tooltip(
        message: socketViewModel.connectionStateDescription,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(socketViewModel.statusIcon, size: 12, color: statusColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                socketViewModel.connectionStateDescription,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
