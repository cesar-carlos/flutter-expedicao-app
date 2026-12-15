import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/data/repositories/separate_item_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../mocks/separate_item_model_mock.dart';

void main() {
  final repository = SeparateItemRepositoryImpl();
  for (final operation in {
    'insert': repository.insert,
    'update': repository.update,
    'delete': repository.delete,
  }.entries) {
    test('bloqueia ${operation.key} da linha antes do socket, inclusive para saldo zero', () async {
      for (final balance in [0.0, 40.0]) {
        final row = createDefaultTestItem().copyWith(quantidadeSeparacao: balance);
        await expectLater(operation.value(row), throwsA(isA<DataError>().having((e) => e.code, 'code', 'READ_ONLY')));
      }
    });
  }
}
