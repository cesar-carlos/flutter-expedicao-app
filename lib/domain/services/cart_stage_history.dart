import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/i_cart_stage.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';

abstract final class CartStageHistory {
  static final _clock = RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$');
  static final _item = RegExp(r'^\d{5}$');

  static Future<T?> latest<T extends ICartStage>({
    required int company,
    required int cart,
    required Future<List<T>> Function(QueryBuilder) load,
    required bool Function(T) matches,
  }) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final rows = await load(
        QueryBuilder()
          ..equals('CodEmpresa', company)
          ..equals('CodCarrinho', cart)
          ..allRows(orderField: 'CodCarrinhoPercurso', thenBy: ['Item']),
      );
      final stage = _latest(rows, company, cart);
      if (stage != null && matches(stage)) return stage;
    }
    return null;
  }

  static T? _latest<T extends ICartStage>(List<T> rows, int company, int cart) {
    final keys = <(int, String)>{};
    T? latest;
    var tied = false;
    for (final row in rows) {
      if (row.codEmpresa != company ||
          row.codCarrinho != cart ||
          row.codCarrinhoPercurso <= 0 ||
          row.codOrigem <= 0 ||
          row.codUsuarioInicio <= 0 ||
          row.origem == ExpeditionOrigem.vazio ||
          row.situacao == ExpeditionSituation.naoLocalizada ||
          row.dataInicio.year <= 1970 ||
          !_clock.hasMatch(row.horaInicio.trim()) ||
          !_item.hasMatch(row.item) ||
          row.item == '00000' ||
          !keys.add((row.codCarrinhoPercurso, row.item))) {
        return null;
      }
      final current = latest;
      if (current == null) {
        latest = row;
        continue;
      }
      final day = _day(row.dataInicio).compareTo(_day(current.dataInicio));
      final order = day != 0 ? day : row.horaInicio.trim().compareTo(current.horaInicio.trim());
      if (order > 0) {
        latest = row;
        tied = false;
      } else if (order == 0) {
        if (row.codCarrinhoPercurso != current.codCarrinhoPercurso) {
          tied = true;
        } else if (row.item.compareTo(current.item) > 0) {
          latest = row;
        }
      }
    }
    if (tied ||
        rows.any(
          (row) =>
              !identical(row, latest) &&
              const {
                ExpeditionSituation.separando,
                ExpeditionSituation.conferindo,
                ExpeditionSituation.embalando,
              }.contains(row.situacao),
        )) {
      return null;
    }
    return latest;
  }

  static DateTime _day(DateTime value) => DateTime.utc(value.year, value.month, value.day);
}
