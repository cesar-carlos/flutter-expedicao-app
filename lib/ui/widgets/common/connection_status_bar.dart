import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/connection_status.dart';

class ConnectionStatusBar extends StatelessWidget {
  const ConnectionStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Consumer<SocketViewModel>(
      builder: (context, socketViewModel, child) {
        final statusColor = socketViewModel.statusColor;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 24,
          width: double.infinity,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.1),
            border: Border(
              top: BorderSide(color: statusColor.withValues(alpha: 0.3), width: 1),
              bottom: BorderSide(color: statusColor.withValues(alpha: 0.3), width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(socketViewModel.statusIcon, size: 14, color: statusColor),
              const SizedBox(width: 6),
              Text(
                socketViewModel.connectionStateDescription,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                  fontSize: UIConstants.tinyFontSize,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
