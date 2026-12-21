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
  Future<void> reviewShortage(ScanPayload row, {bool Function()? current}) async {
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
    final rows = await scans.select(
      document()
        ..equals('CodCarrinhoPercurso', stage.codCarrinhoPercurso)
        ..equals('ItemCarrinhoPercurso', stage.item),
    );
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
    // O servidor cruza ItemSolicitado e ItemMarcaQuebra em todos os carrinhos.
    // A decisão histórica do UUID não determina o total atual.
    final where = QueryBuilder();
    for (final key in ['CodEmpresa', 'CodSepararEstoque', 'Item', 'CodUsuario', 'CodSetorEstoqueUsuario']) {
      where.equals(key, row[key]);
    }
    final coverage = (await SocketRequestHelper.select<ScanPayload>(
      baseEvent: 'separacao.falta.cobertura',
      queryBuilder: where,
      fromJson: (data) => data,
      socket: socket,
    )).single;
    check();
    if (coverage.length != 6 ||
        coverage['CodEmpresa'] is! int ||
        coverage['CodEmpresa'] != line.codEmpresa ||
        coverage['CodSepararEstoque'] is! int ||
        coverage['CodSepararEstoque'] != line.codSepararEstoque ||
        coverage['Item'] != line.item ||
        coverage['CodProduto'] is! int ||
        coverage['CodProduto'] != line.codProduto ||
        coverage['CodUnidadeMedida'] != line.codUnidadeMedida ||
        line.shortageText == null ||
        coverage['Falta'] != line.exactShortage.wireValue) {
      _invalid();
    }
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

  Future<ScanBalance> review(ScanPayload row, String? item) async {
    final stage = await _readStage(row, opening: false);
    QueryBuilder query() => QueryBuilder()
      ..equals('CodEmpresa', row['CodEmpresa'])
      ..equals('CodSepararEstoque', row['CodSepararEstoque'])
      ..equals('CodProduto', row['CodProduto']);
    final line = (await lines.select(query()..allRows()))
        .where(
          (l) =>
              l.codEmpresa == row['CodEmpresa'] &&
              l.codSepararEstoque == row['CodSepararEstoque'] &&
              l.codProduto == row['CodProduto'] &&
              l.codUnidadeMedida == row['CodUnidadeMedida'],
        )
        .single;
    if (!validScanItem(line.item) ||
        !line.exactQuantity.isPositive ||
        line.exactPhysical.scaledValue + line.exactShortage.scaledValue > line.exactQuantity.scaledValue) {
      _invalid();
    }
    final rows = await scans.select(
      query()
        ..equals('CodCarrinhoPercurso', row['CodCarrinhoPercurso'])
        ..equals('ItemCarrinhoPercurso', row['ItemCarrinhoPercurso'])
        ..allRows(),
    );
    for (final scan in rows) {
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
    if (rows.where((r) => r.item == item).length > 1) _invalid();
    final current = rows.where((r) => r.item == item && r.situacao.code == 'SP');
    final active = current.isNotEmpty && stage.situacao.code == 'SEPARANDO';
    if (active && line.exactPhysical.compareTo(current.single.exactQuantity) < 0) _invalid();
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
    return (line: latest, active: active, present: rows.any((r) => r.item == item));
  }
}
