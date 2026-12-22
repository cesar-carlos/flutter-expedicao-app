import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/ui/widgets/common/custom_app_bar.dart';
import 'package:data7_expedicao/ui/widgets/config/config_back_button.dart';
import 'package:data7_expedicao/ui/widgets/config/printer_config_form.dart';

class PrinterConfigScreen extends StatelessWidget {
  const PrinterConfigScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar.withoutSocket(
        title: context.l10n.printerConfigTitle,
        centerTitle: true,
        leading: const ConfigBackButton(),
      ),
      body: const SafeArea(
        child: SingleChildScrollView(padding: EdgeInsets.all(24.0), child: PrinterConfigForm()),
      ),
    );
  }
}
