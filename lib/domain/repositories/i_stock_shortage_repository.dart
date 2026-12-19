import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';

abstract interface class IStockShortageRepository {
  Future<Result<StockShortageContext>> context(
    StockShortageLine line, {
    required int user,
    required int sector,
    required bool correction,
  });
  Future<Result<bool>> resolve(StockShortageCommand command, {bool Function()? allowed});
  Future<Result<Map<String, dynamic>>> execute(StockShortageCommand command);
}
