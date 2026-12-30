import 'dart:convert';

import 'package:data7_expedicao/data/repositories/scan_command.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';
import 'package:hive/hive.dart';

/// Guarda o resultado histórico sem usar as leituras canceladas como saldo ativo.
class ErpItemArchive {
  ErpItemArchive(this.cancelledStage, this.lines);

  final Future<bool> Function(EditKey key) cancelledStage;
  final BasicRepository<SeparateItemModel> lines;

  Future<bool> shortage(String scope, StockShortageCommand command, bool Function() current) async {
    final applied = command.applied;
    final login = command.loginId;
    if (applied == null ||
        login == null ||
        !const {'separacao.falta.registro', 'separacao.falta.correcao'}.contains(command.event)) {
      throw StateError('Falta sem decisão do UUID.');
    }
    final demand = await _archive(
      scope,
      login,
      command.event,
      command.payload,
      applied,
      current,
      demand: command.payload['Item'] as String,
    );
    return demand != null;
  }

  Future<String?> scan(
    String scope,
    int login,
    ScanPayload row,
    String? item,
    String? demand,
    bool Function() current,
  ) => _archive(scope, login, 'separacao.item.bipar', row, item != null, current, scan: item, demand: demand);

  Future<String?> _archive(
    String scope,
    int login,
    String event,
    ScanPayload row,
    bool applied,
    bool Function() current, {
    String? scan,
    String? demand,
  }) async {
    final operation = row['Operacao'];
    final EditKey key = (
      company: row['CodEmpresa'] as int,
      document: row['CodSepararEstoque'] as int,
      route: row['CodCarrinhoPercurso'] as int,
      cart: row['CodCarrinho'] as int,
      item: row['ItemCarrinhoPercurso'] as String,
    );
    if (!current() ||
        login <= 0 ||
        row['CodUsuario'] is! int ||
        row['CodUsuario'] <= 0 ||
        !scope.endsWith('|${row['CodUsuario']}') ||
        (scan != null && !validScanItem(scan)) ||
        key.company <= 0 ||
        key.document <= 0 ||
        key.route <= 0 ||
        key.cart <= 0 ||
        !validScanItem(key.item) ||
        operation is! String ||
        !RegExp(r'^[\da-fA-F]{8}-(?:[\da-fA-F]{4}-){3}[\da-fA-F]{12}$').hasMatch(operation)) {
      throw StateError('Identidade inválida para arquivar a pendência.');
    }
    final cancelled = await cancelledStage(key);
    if (!current()) throw StateError('Sessão alterada.');
    if (!cancelled) return null;
    // Bipagens antigas podem não ter guardado o item da demanda.
    if (demand == null) {
      final line = (await lines.select(
        QueryBuilder()
          ..equals('CodEmpresa', key.company)
          ..equals('CodSepararEstoque', key.document)
          ..equals('CodProduto', row['CodProduto'])
          ..allRows(),
      )).single;
      if (line.codEmpresa != key.company ||
          line.codSepararEstoque != key.document ||
          line.codProduto != row['CodProduto'] ||
          line.codUnidadeMedida != row['CodUnidadeMedida']) {
        throw StateError('Linha de demanda divergente.');
      }
      demand = line.item;
    }
    if (!validScanItem(demand) || !current()) throw StateError('Pendência de outro contexto.');
    final history = await Hive.openBox<String>('archived_se_items');
    if (!current()) throw StateError('Sessão alterada.');
    final id = '${Uri.encodeComponent(scope)}/$login/${key.company}/${key.document}/$event/${operation.toLowerCase()}';
    final value = jsonEncode({
      'event': event,
      'command': row,
      'login': login,
      'Aplicada': applied,
      'ItemLeitura': scan,
      'ItemSolicitado': demand,
      'SituacaoDocumento': 'CANCELADA',
    });
    if (history.containsKey(id) && history.get(id) != value) throw StateError('Histórico do UUID divergente.');
    await history.put(id, value);
    await history.flush();
    return demand;
  }
}
