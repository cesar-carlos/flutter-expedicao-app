import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/presentation/viewmodels/app_update_viewmodel.dart';

class AppUpdateProgressDialog extends StatelessWidget {
  const AppUpdateProgressDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppUpdateViewModel>(
      builder: (context, viewModel, child) {
        return PopScope(
          canPop: !viewModel.isDownloading,
          child: AlertDialog(
            title: Text(context.l10n.appUpdateDownloadingTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (viewModel.isDownloading) ...[
                  LinearProgressIndicator(value: viewModel.downloadProgress),
                  const SizedBox(height: 16),
                  Text(
                    '${(viewModel.downloadProgress * 100).toStringAsFixed(0)}%',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ] else if (viewModel.isInstalling) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(context.l10n.appUpdateInstalling),
                ],
              ],
            ),
            actions: [
              if (viewModel.isDownloading)
                TextButton(
                  key: const Key('app_update_cancel'),
                  onPressed: () {
                    viewModel.cancelDownload();
                    Navigator.of(context).pop();
                  },
                  child: Text(context.l10n.appUpdateCancelButton),
                ),
            ],
          ),
        );
      },
    );
  }
}
