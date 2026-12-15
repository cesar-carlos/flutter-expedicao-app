import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';

SeparateItemModel createTestItem() {
  return SeparateItemModel(
    codEmpresa: 1,
    codSepararEstoque: 999999,
    item: '00001',
    codSetorEstoque: 1,
    origem: ExpeditionOrigem.orcamentoBalcao,
    codOrigem: 1,
    itemOrigem: '00003',
    codLocalArmazenagem: 1,
    codProduto: 1,
    codUnidadeMedida: 'UN',
    quantidade: 40.0,
    quantidadeInterna: 40.0,
    quantidadeExterna: 0.0,
    quantidadeSeparacao: 0.0,
  );
}

SeparateItemModel createDefaultTestItem() {
  return createTestItem();
}

/// O ambiente isolado fornece a linha. Os testes só alteram suas próprias leituras SP.
Future<SeparateItemModel> readTestLine(BasicRepository<SeparateItemModel> lines) async {
  final expected = createDefaultTestItem();
  final row = (await lines.select(
    QueryBuilder()
      ..equals('CodEmpresa', expected.codEmpresa)
      ..equals('CodSepararEstoque', expected.codSepararEstoque)
      ..equals('CodProduto', expected.codProduto)
      ..equals('Item', expected.item),
  )).single;
  if (row.codEmpresa != expected.codEmpresa ||
      row.codSepararEstoque != expected.codSepararEstoque ||
      row.item != expected.item ||
      row.codProduto != expected.codProduto ||
      row.codUnidadeMedida != expected.codUnidadeMedida) {
    throw StateError('A linha retornada não corresponde à separação de teste.');
  }
  return row;
}
