import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/scan_command.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

class ScanReview {
  ScanReview(this.stages, this.lines, this.scans);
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

  Future<bool> review(ScanPayload row, String? item) async {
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
    if (current.isEmpty || stage.situacao.code != 'SEPARANDO') return false;
    if (line.exactPhysical.compareTo(current.single.exactQuantity) < 0) _invalid();
    return true;
  }
}
