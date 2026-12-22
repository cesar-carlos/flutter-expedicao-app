import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';

class ProgressDialog extends StatelessWidget {
  const ProgressDialog(this.message, {super.key, this.compact = false});
  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    content: Row(
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(width: UIConstants.defaultPadding),
        Flexible(child: Text(message)),
      ],
    ),
  );
}
