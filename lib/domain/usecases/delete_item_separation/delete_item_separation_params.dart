import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';

class DeleteItemSeparationParams {
  final SeparationItemConsultationModel expected;

  const DeleteItemSeparationParams(this.expected);

  int get codEmpresa => expected.codEmpresa;
  int get codSepararEstoque => expected.codSepararEstoque;
  String get item => expected.item;

  bool matches(SeparationItemModel row) =>
      row.codEmpresa == codEmpresa &&
      row.codSepararEstoque == codSepararEstoque &&
      row.item == item &&
      row.situacao == expected.situacao &&
      row.codCarrinhoPercurso == expected.codCarrinhoPercurso &&
      row.itemCarrinhoPercurso == expected.itemCarrinhoPercurso &&
      row.codProduto == expected.codProduto &&
      row.codUnidadeMedida == expected.codUnidadeMedida &&
      row.codSeparador == expected.codSeparador &&
      row.sessionId == expected.sessionId &&
      row.exactQuantity == expected.exactQuantity &&
      row.dataSeparacao.isAtSameMomentAs(expected.dataSeparacao) &&
      row.horaSeparacao == expected.horaSeparacao;

  bool get isValid {
    return codEmpresa > 0 && codSepararEstoque > 0 && item.isNotEmpty;
  }

  List<String> get validationErrors {
    final List<String> errors = [];
    if (codEmpresa <= 0) errors.add('Código da empresa deve ser maior que zero');
    if (codSepararEstoque <= 0) errors.add('Código de separar estoque deve ser maior que zero');
    if (item.isEmpty) errors.add('Item não pode estar vazio');
    return errors;
  }
}
