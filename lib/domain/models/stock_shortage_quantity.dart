import 'package:data7_expedicao/core/results/app_failure.dart';

final class StockShortageQuantity implements Comparable<StockShortageQuantity> {
  final BigInt scaledValue;

  const StockShortageQuantity._(this.scaledValue);

  factory StockShortageQuantity.parse(String value, {bool localized = false}) {
    final text = localized ? value.trim().replaceAll(',', '.') : value;
    if (!RegExp(r'^(0|[1-9]\d{0,13})(\.\d{1,4})?$').hasMatch(text)) {
      throw const StockShortageQuantityFailure();
    }
    final parts = text.split('.');
    final fraction = parts.length == 2 ? parts[1] : '';
    return StockShortageQuantity._(
      BigInt.parse(parts[0]) * BigInt.from(10000) + BigInt.parse(fraction.padRight(4, '0')),
    );
  }

  bool get isPositive => scaledValue > BigInt.zero;

  String get wireValue => formatScaled(scaledValue);

  static String formatScaled(BigInt scaledValue) {
    final scale = BigInt.from(10000);
    return '${scaledValue ~/ scale}.${(scaledValue % scale).toString().padLeft(4, '0')}';
  }

  bool fitsDemand({required StockShortageQuantity physical, required StockShortageQuantity demand}) =>
      isPositive && physical.scaledValue + scaledValue <= demand.scaledValue;

  @override
  int compareTo(StockShortageQuantity other) => scaledValue.compareTo(other.scaledValue);

  @override
  bool operator ==(Object other) => other is StockShortageQuantity && other.scaledValue == scaledValue;

  @override
  int get hashCode => scaledValue.hashCode;
}

final class StockShortageQuantityFailure extends AppFailure {
  const StockShortageQuantityFailure()
    : super(
        message: 'Informe uma quantidade válida, com até 14 dígitos inteiros e quatro casas decimais.',
        code: 'INVALID_QUANTITY',
      );
}
