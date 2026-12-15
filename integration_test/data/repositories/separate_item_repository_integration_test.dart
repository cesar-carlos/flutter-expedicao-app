import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/data/repositories/separate_item_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/separation_item_repository_impl.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test/core/socket_integration_test_base.dart';
import '../../../test/mocks/separate_item_model_mock.dart';
import '../../../test/mocks/separation_item_model_mock.dart';

void main() {
  final lines = SeparateItemRepositoryImpl();
  final scans = SeparationItemRepositoryImpl();
  setUpAll(SocketIntegrationTestBase.setupSocket);
  tearDownAll(SocketIntegrationTestBase.tearDownSocket);

  test('servidor recalcula o saldo ao inserir e excluir SP sem gravação direta da linha', () async {
    final before = await readTestLine(lines);
    final forced = before.copyWith(quantidadeSeparacao: before.quantidadeSeparacao + 10);
    await expectLater(lines.update(forced), throwsA(isA<DataError>().having((e) => e.code, 'code', 'READ_ONLY')));
    expect((await readTestLine(lines)).quantidadeSeparacao, before.quantidadeSeparacao);

    final scan = createDefaultTestSeparationItem().copyWith(
      item: '00000',
      sessionId: SocketConfig.sessionId!,
      situacao: ExpeditionItemSituation.separado,
      quantidade: 0.375,
    );
    final inserted = (await scans.insert(scan)).single;
    expect(inserted.sessionId, scan.sessionId);
    expect(inserted.item, matches(r'^(?!00000)\d{5}$'));
    expect(inserted.codEmpresa, before.codEmpresa);
    expect(inserted.codSepararEstoque, before.codSepararEstoque);
    expect(inserted.codCarrinhoPercurso, scan.codCarrinhoPercurso);
    expect(inserted.itemCarrinhoPercurso, scan.itemCarrinhoPercurso);
    expect(inserted.codProduto, before.codProduto);
    expect(inserted.codUnidadeMedida, before.codUnidadeMedida);
    expect(inserted.situacao, ExpeditionItemSituation.separado);
    try {
      expect(inserted.quantidade, scan.quantidade);
      final after = await readTestLine(lines);
      expect(after.quantidadeSeparacao, closeTo(before.quantidadeSeparacao + scan.quantidade, 0.00001));
    } finally {
      await scans.delete(inserted);
    }
    expect((await readTestLine(lines)).quantidadeSeparacao, before.quantidadeSeparacao);
  });
}
