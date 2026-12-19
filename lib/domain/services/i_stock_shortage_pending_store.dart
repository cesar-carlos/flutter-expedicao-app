import 'package:data7_expedicao/domain/models/stock_shortage.dart';

abstract interface class IStockShortagePendingStore {
  Future<List<StockShortageLine>> lines(String scope, int company);
  Future<StockShortageCommand?> read(String scope, StockShortageLine line);
  Future<void> write(String scope, StockShortageLine line, StockShortageCommand command);
  Future<void> remove(String scope, StockShortageLine line);
  Future<bool> hasPending(String scope, int company, int separation);
}
