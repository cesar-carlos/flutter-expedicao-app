import 'package:flutter/foundation.dart';

abstract final class StockShortageFeature {
  static const bool internalTest = bool.fromEnvironment('FALTA_ESTOQUE_TESTE', defaultValue: false);

  static bool get isEnabled => kDebugMode || internalTest;
}
