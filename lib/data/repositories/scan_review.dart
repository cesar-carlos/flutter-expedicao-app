import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/scan_command.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

typedef ScanBalance = ({SeparateItemModel line, bool active, bool present});

class ScanReview {
  ScanReview(this.stages, this.lines, this.scans, {this.socket});
  final Object? socket;
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final BasicRepository<SeparateItemModel> lines;
  final BasicRepository<SeparationItemModel> scans;
  Never _invalid() =>
      throw DataFailure(code: '50092', message: 'Confira o estágio, as leituras e o saldo do carrinho.');

  Future<int> stage(ScanPayload row) async => (await _readStage(row, opening: true)).codCarrinho;

  Future<ExpeditionCartRouteInternshipConsultationModel> _readStage(ScanPayload row, {required bool opening}) async {
    final stage = (await stages.selectConsultation(
      QueryBuilder()
        ..equals('CodEmpresa', row['CodEmpresa'])
        ..equals('CodCarrinhoPercurso', row['CodCarrinhoPercurso'])
        ..equals('Item', row['ItemCarrinhoPercurso']),
    )).single;
    if (stage.codEmpresa != row['CodEmpresa'] ||
        stage.codOrigem != row['CodSepararEstoque'] ||
        stage.origem.code != 'SE' ||
        stage.codCarrinhoPercurso != row['CodCarrinhoPercurso'] ||
        stage.item != row['ItemCarrinhoPercurso'] ||
        stage.codCarrinho <= 0 ||
        (opening
            ? stage.situacao.code != 'SEPARANDO'
            : stage.codCarrinho != row['CodCarrinho'] ||
                  !const {'SEPARANDO', 'SEPARADO', 'AGRUPADO', 'CANCELADA'}.contains(stage.situacao.code))) {
      _invalid();
    }
    return stage;
  }

  // O UUID prova a decisão. O saldo atual pode refletir outra correção,
  // exclusão de QE ou cancelamento posterior à primeira confirmação.
  Future<void> proveDeletion(ScanPayload row) async {
    const fields = [
      'CodEmpresa',
      'CodSepararEstoque',
      'Item',
      'CodUsuario',
      'CodSetorEstoqueUsuario',
      'Ocorrencia',
      'ItemMarca',
      'CodCarrinho',
      'CodCarrinhoPercurso',
      'ItemCarrinhoPercurso',
    ];
    final query = QueryBuilder();
    for (final field in fields) {
      final value = row[field];
      final valid = switch (field) {
        'Ocorrencia' =>
          value is String && RegExp(r'^[\da-fA-F]{8}-(?:[\da-fA-F]{4}-){3}[\da-fA-F]{12}$').hasMatch(value),
        'Item' || 'ItemMarca' || 'ItemCarrinhoPercurso' => validScanItem(value),
        _ => value is int && value >= (field == 'CodSetorEstoqueUsuario' ? 0 : 1) && value <= 2147483647,
      };
      if (!valid) _invalid();
      query.equals(field, value);
    }
    final rows = await SocketRequestHelper.select<ScanPayload>(
      baseEvent: 'separacao.falta.exclusao.consulta',
      queryBuilder: query,
      fromJson: (data) => data,
      socket: socket,
    );
    if (rows.length != 1 ||
        rows.single.length != 12 ||
        rows.single['Cancelada'] != true ||
        rows.single['Falta'] != '0.0000' ||
        fields.any((field) {
          final actual = rows.single[field];
          if (field == 'Ocorrencia') {
            return actual is! String || actual.toLowerCase() != row[field].toString().toLowerCase();
          }
          return (row[field] is int && actual is! int) || actual != row[field];
        })) {
      throw DataFailure(
        code: 'QE_PENDING',
        message: 'Exclusão de falta não comprovada. Confira a marca e a ocorrência.',
      );
    }
  }

  Future<void> reviewShortage(ScanPayload row, {bool Function()? current, bool deletion = false}) async {
    void check() {
      if (current?.call() == false) _invalid();
    }

    check();
    QueryBuilder document() => QueryBuilder()
      ..equals('CodEmpresa', row['CodEmpresa'])
      ..equals('CodSepararEstoque', row['CodSepararEstoque'])
      ..allRows();
    Future<SeparateItemModel> readLine() async {
      check();
      final line = (await lines.select(document()..equals('Item', row['Item']))).single;
      check();
      if (line.codEmpresa != row['CodEmpresa'] ||
          line.codSepararEstoque != row['CodSepararEstoque'] ||
          !validScanItem(line.item) ||
          line.item != row['Item'] ||
          line.codProduto <= 0 ||
          line.codUnidadeMedida.trim().isEmpty ||
          !line.exactQuantity.isPositive ||
          line.exactPhysical.scaledValue + line.exactShortage.scaledValue > line.exactQuantity.scaledValue) {
        _invalid();
      }
      return line;
    }

    final stage = await _readStage(row, opening: false);
    final line = await readLine();
    Future<List<SeparationItemModel>> readScans() => scans.select(
      document()
        ..equals('CodCarrinhoPercurso', stage.codCarrinhoPercurso)
        ..equals('ItemCarrinhoPercurso', stage.item),
    );
    final rows = await readScans();
    check();
    final items = <String>{};
    for (final scan in rows) {
      if (scan.codEmpresa != line.codEmpresa ||
          scan.codSepararEstoque != line.codSepararEstoque ||
          scan.codCarrinhoPercurso != stage.codCarrinhoPercurso ||
          scan.itemCarrinhoPercurso != stage.item ||
          !validScanItem(scan.item) ||
          !items.add(scan.item) ||
          !scan.exactQuantity.isPositive ||
          !const {'SP', 'FN', 'CA', 'QE'}.contains(scan.situacao.code)) {
        _invalid();
      }
    }
    if (deletion &&
        (items.contains(row['ItemMarca']) ||
            line.exactShortage.isPositive ||
            line.codProduto != row['CodProduto'] ||
            line.codUnidadeMedida != row['CodUnidadeMedida'])) {
      _invalid();
    }
    await _coverage(row, line, check);
    _verifyReadings(rows, await readScans());
    final latest = await readLine();
    if (latest.shortageText == null ||
        latest.codProduto != line.codProduto ||
        latest.codUnidadeMedida != line.codUnidadeMedida ||
        latest.exactQuantity.compareTo(line.exactQuantity) != 0 ||
        latest.exactPhysical.compareTo(line.exactPhysical) != 0 ||
        latest.exactShortage.compareTo(line.exactShortage) != 0 ||
        (await _readStage(row, opening: false)).situacao != stage.situacao) {
      _invalid();
    }
    check();
  }

  Future<void> _coverage(ScanPayload row, SeparateItemModel line, [void Function()? check]) async {
    // O servidor cruza ItemSolicitado e ItemMarcaQuebra em todos os carrinhos.
    // A decisão histórica do UUID não determina o total atual.
    final where = QueryBuilder();
    for (final key in ['CodEmpresa', 'CodSepararEstoque', 'Item', 'CodUsuario', 'CodSetorEstoqueUsuario']) {
      where.equals(key, key == 'Item' ? line.item : row[key]);
    }
    final coverage = (await SocketRequestHelper.select<ScanPayload>(
      baseEvent: 'separacao.falta.cobertura',
      queryBuilder: where,
      fromJson: (data) => data,
      socket: socket,
    )).single;
    check?.call();
    if (coverage.length != 6 ||
        coverage['CodEmpresa'] is! int ||
        coverage['CodEmpresa'] != line.codEmpresa ||
        coverage['CodSepararEstoque'] is! int ||
        coverage['CodSepararEstoque'] != line.codSepararEstoque ||
        coverage['Item'] != line.item ||
        coverage['CodProduto'] is! int ||
        coverage['CodProduto'] != line.codProduto ||
        coverage['CodUnidadeMedida'] != line.codUnidadeMedida ||
        coverage['Falta'] != line.exactShortage.wireValue) {
      _invalid();
    }
  }

  Future<ScanBalance> review(ScanPayload row, String? item) async {
    final stage = await _readStage(row, opening: false);
    QueryBuilder query() => QueryBuilder()
      ..equals('CodEmpresa', row['CodEmpresa'])
      ..equals('CodSepararEstoque', row['CodSepararEstoque'])
      ..equals('CodProduto', row['CodProduto']);
    final line = (await lines.select(query()..allRows())).single;
    if (line.codEmpresa != row['CodEmpresa'] ||
        line.codSepararEstoque != row['CodSepararEstoque'] ||
        line.codProduto != row['CodProduto'] ||
        line.codUnidadeMedida != row['CodUnidadeMedida'] ||
        !validScanItem(line.item) ||
        !line.exactQuantity.isPositive ||
        line.exactPhysical.scaledValue + line.exactShortage.scaledValue > line.exactQuantity.scaledValue) {
      _invalid();
    }
    Future<List<SeparationItemModel>> readScans() => scans.select(
      query()
        ..equals('CodCarrinhoPercurso', row['CodCarrinhoPercurso'])
        ..equals('ItemCarrinhoPercurso', row['ItemCarrinhoPercurso'])
        ..allRows(),
    );
    final rows = await readScans();
    final seen = <String>{};
    var physical = BigInt.zero;
    for (final scan in rows) {
      if (!validScanItem(scan.item) ||
          !seen.add(scan.item) ||
          !scan.exactQuantity.isPositive ||
          !const {'SP', 'FN', 'CA', 'QE'}.contains(scan.situacao.code)) {
        _invalid();
      }
      if (stage.situacao.code != 'CANCELADA' && const {'SP', 'FN'}.contains(scan.situacao.code)) {
        if (scan.codUnidadeMedida != line.codUnidadeMedida) _invalid();
        physical += scan.exactQuantity.scaledValue;
      }
      if (scan.codEmpresa != row['CodEmpresa'] ||
          scan.codSepararEstoque != row['CodSepararEstoque'] ||
          scan.codCarrinhoPercurso != row['CodCarrinhoPercurso'] ||
          scan.itemCarrinhoPercurso != row['ItemCarrinhoPercurso'] ||
          scan.codProduto != row['CodProduto']) {
        _invalid();
      }
      if (scan.item == item &&
          (scan.codSeparador != row['CodUsuario'] ||
              scan.codUnidadeMedida != row['CodUnidadeMedida'] ||
              scan.exactQuantity.wireValue != row['Quantidade'] ||
              !const {'SP', 'FN', 'CA'}.contains(scan.situacao.code))) {
        _invalid();
      }
    }
    // O F8 ou a lixeira pode ter removido a leitura após o commit. Só o UUID prova a autoria.
    if (physical > line.exactPhysical.scaledValue) _invalid();
    // O servidor também confronta o físico da linha única com todas as SP/FN válidas.
    await _coverage(row, line);
    final latest = (await lines.select(
      query()
        ..equals('Item', line.item)
        ..allRows(),
    )).single;
    if (latest.codEmpresa != line.codEmpresa ||
        latest.codSepararEstoque != line.codSepararEstoque ||
        latest.item != line.item ||
        latest.codProduto != line.codProduto ||
        latest.codUnidadeMedida != line.codUnidadeMedida ||
        latest.exactPhysical != line.exactPhysical ||
        latest.exactShortage != line.exactShortage ||
        latest.exactQuantity != line.exactQuantity ||
        (await _readStage(row, opening: false)).situacao != stage.situacao) {
      _invalid();
    }
    // Uma remoção e outra bipagem podem preservar exatamente o mesmo saldo.
    final fresh = await readScans();
    _verifyReadings(rows, fresh);
    final current = fresh.where((scan) => scan.item == item).firstOrNull;
    final active = current?.situacao.code == 'SP' && stage.situacao.code == 'SEPARANDO';
    return (line: latest, active: active, present: current != null);
  }

  void _verifyReadings(List<SeparationItemModel> rows, List<SeparationItemModel> fresh) {
    final original = {for (final scan in rows) scan.item: scan};
    for (final scan in fresh) {
      final previous = original.remove(scan.item);
      if (previous == null || !previous.sameReadingAs(scan)) _invalid();
    }
    if (original.isNotEmpty) _invalid();
  }
}
