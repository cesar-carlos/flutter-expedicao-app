import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/common/title_with_connection_status.dart';

class SeparatedProductsTitleWithConnectionStatus extends StatelessWidget {
  const SeparatedProductsTitleWithConnectionStatus({super.key});

  @override
  Widget build(BuildContext context) {
    return const TitleWithConnectionStatus(title: 'Produtos Separados');
  }
}
