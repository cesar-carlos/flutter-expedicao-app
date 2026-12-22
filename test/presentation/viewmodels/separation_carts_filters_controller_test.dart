import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/filter/carts_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/separation_carts_filters_controller.dart';

class _Storage extends Fake implements IFiltersStorageService {
  final saved = Completer<CartsFiltersModel>();
  @override
  Future<CartsFiltersModel> loadCartsFilters() => saved.future;
  @override
  Future<void> clearCartsFilters() async {}
}

void main() {
  for (final code in [null, 'N', 'S']) {
    test('should keep grouping $code identical on first load and reload', () async {
      final storage = _Storage();
      final filters = CartsFiltersModel.fromJson({'carrinhoAgrupador': code});
      storage.saved.complete(CartsFiltersModel.fromJson(filters.toJson()));
      final controller = SeparationCartsFiltersController(storage: storage);
      final initial = QueryBuilder();
      await controller.loadSavedAndApplyToQuery(initial);
      final reload = QueryBuilder();
      controller.applyToQueryWithoutSituacao(reload);
      expect(controller.hasActive, code != null);
      expect(reload.buildWhereParams(), initial.buildWhereParams());
      if (code == null) {
        expect(initial.buildWhereParams(), isNull);
      } else {
        final condition = initial.buildWhereParams()!.single;
        expect(condition['key'], 'CarrinhoAgrupador');
        expect(condition['value'], code);
      }
    });
  }
  test('should not restore an older result after clearing', () async {
    final storage = _Storage();
    final controller = SeparationCartsFiltersController(storage: storage);
    final query = QueryBuilder();
    final pending = controller.loadSavedAndApplyToQuery(query);
    await controller.clear();
    storage.saved.complete(CartsFiltersModel.fromJson({'carrinhoAgrupador': 'N'}));
    await pending;
    expect(controller.hasActive, isFalse);
    expect(query.buildWhereParams(), isNull);
  });
}
