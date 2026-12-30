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

  factory StockShortageQuantity.fromScaled(BigInt value) {
    if (value.isNegative || value >= BigInt.from(10).pow(18)) throw const StockShortageQuantityFailure();
    return StockShortageQuantity._(value);
  }

  static final maximum = StockShortageQuantity.parse('99999999999999.9999');
  static final one = StockShortageQuantity.parse('1');
  static final zero = StockShortageQuantity._(BigInt.zero);
  num get numeric => scaledValue % BigInt.from(10000) == BigInt.zero
      ? (scaledValue ~/ BigInt.from(10000)).toInt()
      : double.parse(wireValue);
  String get display => wireValue.replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

  StockShortageQuantity operator +(StockShortageQuantity other) =>
      StockShortageQuantity.fromScaled(scaledValue + other.scaledValue);

  StockShortageQuantity remainingAfter(StockShortageQuantity other) =>
      other.scaledValue >= scaledValue ? zero : StockShortageQuantity._(scaledValue - other.scaledValue);

  bool get isPositive => scaledValue > BigInt.zero;

  String get wireValue => formatScaled(scaledValue);

  static String formatScaled(BigInt scaledValue) {
    if (scaledValue.isNegative) return '-${formatScaled(-scaledValue)}';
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
