import 'dart:convert';
import 'dart:io';

import 'package:data7_expedicao/data/datasources/erp_item_archive.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import '../../mocks/separate_item_model_mock.dart';
import '../../support/in_memory_separation_item_repositories.dart';

void main() {
  late Directory directory;
  const row = {
    'CodEmpresa': 1,
    'CodSepararEstoque': 999999,
    'CodCarrinhoPercurso': 9,
    'CodCarrinho': 8,
    'ItemCarrinhoPercurso': '00001',
    'CodUsuario': 3,
    'Operacao': 'aabbccdd-0000-4000-8000-000000000001',
  };
  const scan = {...row, 'CodProduto': 1, 'CodUnidadeMedida': 'UN', 'Quantidade': '0.0001'};
  const scope = 'local|3';
  late ErpItemArchive archive;
  late Box<String> history;
  late bool cancelled;
  late bool current;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('erp_item_');
    Hive.init(directory.path);
    history = await Hive.openBox<String>('archived_se_items');
    cancelled = true;
    current = true;
    archive = ErpItemArchive((key) async {
      expect(key, (company: 1, document: 999999, route: 9, cart: 8, item: '00001'));
      return cancelled;
    }, InMemorySeparateItemRepository([createTestItem()]));
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('should archive the exact scan once and never overwrite its decision after restart', () async {
    Future<String?> recover(String? item) => archive.scan(scope, 11, scan, item, null, () => current);
    cancelled = false;
    expect(await recover('00023'), isNull);
    expect(history.isEmpty, isTrue);
    cancelled = true;
    expect(await recover('00023'), '00001');
    await history.close();
    expect(await recover('00023'), '00001');
    await expectLater(recover(null), throwsStateError);
    final result = jsonDecode(Hive.box<String>('archived_se_items').values.single);
    expect(result['command'], scan);
    expect(result['ItemLeitura'], '00023');
    expect(result['Aplicada'], isTrue);
    expect(result['SituacaoDocumento'], 'CANCELADA');
  });

  for (final event in ['separacao.falta.registro', 'separacao.falta.correcao']) {
    test('should require the original operator and a durable decision for $event', () async {
      final command = StockShortageCommand(event, {...row, 'Item': '00021'}, loginId: 11);
      await expectLater(archive.shortage(scope, command, () => current), throwsStateError);
      final sealed = command.decided(false);
      await expectLater(archive.shortage('local|4', sealed, () => current), throwsStateError);
      current = false;
      await expectLater(archive.shortage(scope, sealed, () => current), throwsStateError);
      expect(history.isEmpty, isTrue);
      current = true;
      expect(await archive.shortage(scope, sealed, () => current), isTrue);
      final result = jsonDecode(history.values.single);
      expect(result['Aplicada'], isFalse);
      expect(result['ItemSolicitado'], '00021');
      expect(result['event'], event);
    });
  }
}
