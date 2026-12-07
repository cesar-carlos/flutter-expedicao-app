import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';

void main() {
  test('should preserve all digits when parsing the maximum quantity', () {
    expect(StockShortageQuantity.parse('99999999999999.9999').wireValue, '99999999999999.9999');
  });

  test('should normalize decimal comma when parsing operator input', () {
    expect(StockShortageQuantity.parse(' 2,5 ', localized: true).wireValue, '2.5000');
  });

  test('should compare equal when precision differs only by trailing zeros', () {
    expect(StockShortageQuantity.parse('2.5'), StockShortageQuantity.parse('2.5000'));
  });

  for (final invalid in ['-1', '+1', '1e2', '1.00001', '01', '', '1,5', '100000000000000', 'NaN', ' 1 ']) {
    test('should reject invalid wire quantity $invalid without rounding', () {
      expect(() => StockShortageQuantity.parse(invalid), throwsA(isA<StockShortageQuantityFailure>()));
    });
  }

  test('should accept exact coverage and reject a fractional excess', () {
    final physical = StockShortageQuantity.parse('7');
    final demand = StockShortageQuantity.parse('10');
    expect(StockShortageQuantity.parse('3').fitsDemand(physical: physical, demand: demand), isTrue);
    expect(StockShortageQuantity.parse('3.0001').fitsDemand(physical: physical, demand: demand), isFalse);
    expect(StockShortageQuantity.parse('0').fitsDemand(physical: physical, demand: demand), isFalse);
  });
}
