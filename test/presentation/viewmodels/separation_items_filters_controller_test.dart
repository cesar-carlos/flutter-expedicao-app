import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/filter/separate_items_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/separation_items_filters_controller.dart';

class _Store extends Fake implements IFiltersStorageService {
  final writes = <String>[];
  Completer<void>? hold;
  final response = Completer<SeparateItemsFiltersModel>();
  @override
  Future<SeparateItemsFiltersModel> loadSeparateItemsFilters() => response.future;
  @override
  Future<void> clearSeparateItemsFilters() async {
    writes.add('clear');
  }

  @override
  Future<void> saveSeparateItemsFilters(SeparateItemsFiltersModel filters) async {
    await hold?.future;
    writes.add(filters.codProduto!);
  }
}

void main() {
  test('should ignore a late product filter read after clearing', () async {
    final storage = _Store();
    final c = SeparationItemsFiltersController(storage: storage);
    final query = QueryBuilder();
    final pending = c.loadSavedAndApplyToQuery(query);
    await c.clear();
    storage.response.complete(const SeparateItemsFiltersModel(codProduto: '123'));
    await pending;
    expect(c.hasActive, isFalse);
    expect(query.buildWhereParams(), isNull);
  });
  test('should reset both initial and subsequent queries on empty storage', () async {
    final storage = _Store();
    final c = SeparationItemsFiltersController(storage: storage);
    final a = QueryBuilder();
    final b = QueryBuilder();
    await c.apply(const SeparateItemsFiltersModel(codProduto: '123'));
    storage.response.complete(const SeparateItemsFiltersModel());
    await c.loadSavedAndApplyToQuery(a);
    c.applyToQuery(b);
    expect(c.hasActive, isFalse);
    expect(a.buildWhereParams(), isNull);
    expect(b.buildWhereParams(), isNull);
  });

  test('should persist changes in confirmation order even with a slow write', () async {
    final storage = _Store()..hold = Completer<void>();
    final controller = SeparationItemsFiltersController(storage: storage);
    final first = controller.apply(const SeparateItemsFiltersModel(codProduto: '5'));
    final clear = controller.clear();
    final last = controller.apply(const SeparateItemsFiltersModel(codProduto: '8'));
    final query = QueryBuilder();
    await controller.loadSavedAndApplyToQuery(query);
    expect(query.buildWhereParams()!.single['value'], '8');
    expect(storage.writes, isEmpty);
    storage.hold!.complete();
    await Future.wait([first, clear, last]);
    expect(storage.writes, ['5', 'clear', '8']);
  });
}
