import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/presentation/viewmodels/config_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/custom_app_bar.dart';
import 'package:data7_expedicao/ui/widgets/common/dialogs/confirmation_dialog.dart';
import 'package:data7_expedicao/ui/widgets/config/config_back_button.dart';
import 'package:data7_expedicao/ui/widgets/config/server_config_form.dart';

class ConfigScreen extends StatelessWidget {
  const ConfigScreen({super.key});

  Future<void> _handleReset(BuildContext context) async {
    final configViewModel = context.read<ConfigViewModel>();

    if (!context.mounted) return;

    final confirmed =
        await confirmAction(
          context,
          title: 'Resetar Configuração do Servidor',
          message: 'Isso irá restaurar apenas as configurações do servidor. Deseja continuar?',
          confirmLabel: 'Resetar',
          style: ConfirmationStyle.filled,
        ).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha ao exibir dialog de reset de configuração',
            tag: 'ConfigScreen',
            error: e,
            stackTrace: s,
          );
          return false;
        });

    if (confirmed != true) {
      return;
    }

    try {
      await configViewModel.resetServerConfig();
    } catch (e, stackTrace) {
      AppLogger.warning(
        'Falha ao resetar configuração do servidor',
        tag: 'ConfigScreen',
        error: e,
        stackTrace: stackTrace,
      );
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível resetar a configuração. Tente novamente.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.all(16),
        ),
      );
      return;
    }

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Configuração do servidor resetada!'),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar.withoutSocket(
        title: context.l10n.serverConfigTitle,
        centerTitle: true,
        leading: const ConfigBackButton(),
        actions: [
          IconButton(
            onPressed: () {
              unawaited(
                _handleReset(context).catchError((Object e, StackTrace s) {
                  AppLogger.warning('Falha no fluxo de reset (config)', tag: 'ConfigScreen', error: e, stackTrace: s);
                }),
              );
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Resetar servidor',
          ),
        ],
      ),
      body: const SafeArea(
        child: SingleChildScrollView(padding: EdgeInsets.all(24.0), child: ServerConfigForm()),
      ),
    );
  }
}
