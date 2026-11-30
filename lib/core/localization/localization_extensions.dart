import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/l10n/app_localizations.dart';

extension LocalizationExtension on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}
