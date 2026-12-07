import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';

class StockShortageCoverage {
  final StockShortageQuantity demand;
  final StockShortageQuantity physical;
  final StockShortageQuantity shortage;
  const StockShortageCoverage({required this.demand, required this.physical, required this.shortage});

  factory StockShortageCoverage.fromValues(Object? demand, Object? physical, Object? shortage) => StockShortageCoverage(
    demand: StockShortageQuantity.parse(demand.toString()),
    physical: StockShortageQuantity.parse(physical.toString()),
    shortage: StockShortageQuantity.parse(shortage.toString()),
  );

  bool get isCovered => physical.scaledValue + shortage.scaledValue == demand.scaledValue;
  String get remaining {
    final value = demand.scaledValue - physical.scaledValue - shortage.scaledValue;
    if (value <= BigInt.zero) return '0.0000';
    return '${value ~/ BigInt.from(10000)}.${(value % BigInt.from(10000)).toString().padLeft(4, '0')}';
  }
}
