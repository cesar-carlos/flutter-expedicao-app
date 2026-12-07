import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_coverage.dart';

void main() {
  test('should cover seven physical plus three missing without changing physical', () {
    final coverage = StockShortageCoverage.fromValues('10', '7', '3');
    expect(coverage.isCovered, isTrue);
    expect(coverage.physical.wireValue, '7.0000');
  });
  test('should preserve a fractional remainder above double exact integer precision', () {
    final coverage = StockShortageCoverage.fromValues('99999999999999.9999', '99999999999999.9997', '0.0001');
    expect(coverage.isCovered, isFalse);
    expect(coverage.remaining, '0.0001');
  });
  test('should not cover a short line with excess on a different line', () {
    expect(StockShortageCoverage.fromValues('10', '7', '2').isCovered, isFalse);
    expect(StockShortageCoverage.fromValues('10', '7', '4').isCovered, isFalse);
  });
}
