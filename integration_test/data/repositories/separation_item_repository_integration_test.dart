import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';

import '../../../test/mocks/separation_item_model_mock.dart';
import '../../../test/core/socket_integration_test_base.dart';
import '../../../test/core/scan_integration_fixture.dart';

void main() {
  final repository = scanFixture();
  setUpAll(SocketIntegrationTestBase.setupSocket);
  tearDownAll(SocketIntegrationTestBase.tearDownSocket);
  test('bipagem recebe Item gerado e bloqueia alteração por CRUD', () async {
    final request = createDefaultTestSeparationItem().copyWith(
      item: '00000',
      sessionId: SocketConfig.sessionId!,
      situacao: ExpeditionItemSituation.separado,
    );
    final result = (await repository.insert(request)).single;
    try {
      expect(result.item, matches(r'^(?!00000)\d{5}$'));
      expect(result.situacao, ExpeditionItemSituation.separado);
      expect(result.sessionId, request.sessionId);
      expect(result.codProduto, request.codProduto);
      expect(result.exactQuantity, request.exactQuantity);
      await expectLater(repository.update(result), throwsA(isA<DataError>()));
    } finally {
      final deleted = (await repository.delete(result)).single;
      expect(deleted.item, result.item);
      expect(deleted.codSepararEstoque, result.codSepararEstoque);
    }
  });
}
