import 'package:data7_expedicao/core/utils/app_helper.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/core/utils/json_parse_helpers.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/core/results/index.dart';

class SeparationItemModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final String sessionId;
  final ExpeditionItemSituation situacao;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codSeparador;
  final String nomeSeparador;
  final DateTime dataSeparacao;
  final String horaSeparacao;
  final int codProduto;
  final String codUnidadeMedida;
  final double quantidade;
  // O double atende à UI. A foto e a reconciliação usam o texto original.
  final String? quantityText;
  // Vínculo de leitura do servidor. Não faz parte das mutações.
  final String? itemSolicitadoQE;
  late final StockShortageQuantity exactQuantity = StockShortageQuantity.parse(quantityText ?? quantidade.toString());

  SeparationItemModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    required this.sessionId,
    required this.situacao,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.codSeparador,
    required this.nomeSeparador,
    required this.dataSeparacao,
    required this.horaSeparacao,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.quantidade,
    this.quantityText,
    this.itemSolicitadoQE,
  });

  SeparationItemModel copyWith({
    int? codEmpresa,
    int? codSepararEstoque,
    String? item,
    String? sessionId,
    ExpeditionItemSituation? situacao,
    int? codCarrinhoPercurso,
    String? itemCarrinhoPercurso,
    int? codSeparador,
    String? nomeSeparador,
    DateTime? dataSeparacao,
    String? horaSeparacao,
    int? codProduto,
    String? codUnidadeMedida,
    double? quantidade,
  }) {
    return SeparationItemModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codSepararEstoque: codSepararEstoque ?? this.codSepararEstoque,
      item: item ?? this.item,
      sessionId: sessionId ?? this.sessionId,
      situacao: situacao ?? this.situacao,
      codCarrinhoPercurso: codCarrinhoPercurso ?? this.codCarrinhoPercurso,
      itemCarrinhoPercurso: itemCarrinhoPercurso ?? this.itemCarrinhoPercurso,
      codSeparador: codSeparador ?? this.codSeparador,
      nomeSeparador: nomeSeparador ?? this.nomeSeparador,
      dataSeparacao: dataSeparacao ?? this.dataSeparacao,
      horaSeparacao: horaSeparacao ?? this.horaSeparacao,
      codProduto: codProduto ?? this.codProduto,
      codUnidadeMedida: codUnidadeMedida ?? this.codUnidadeMedida,
      quantidade: quantidade ?? this.quantidade,
      itemSolicitadoQE: itemSolicitadoQE,
      quantityText: quantidade == null ? quantityText : null,
    );
  }

  factory SeparationItemModel.fromConsulta(SeparationItemModel model) {
    return SeparationItemModel(
      codEmpresa: model.codEmpresa,
      codSepararEstoque: model.codSepararEstoque,
      item: model.item,
      sessionId: model.sessionId,
      situacao: model.situacao,
      codCarrinhoPercurso: model.codCarrinhoPercurso,
      itemCarrinhoPercurso: model.itemCarrinhoPercurso,
      codSeparador: model.codSeparador,
      nomeSeparador: model.nomeSeparador,
      dataSeparacao: model.dataSeparacao,
      horaSeparacao: model.horaSeparacao,
      codProduto: model.codProduto,
      codUnidadeMedida: model.codUnidadeMedida,
      quantidade: model.quantidade,
      quantityText: model.quantityText,
      itemSolicitadoQE: model.itemSolicitadoQE,
    );
  }

  factory SeparationItemModel.fromJson(Map<String, dynamic> json) {
    // Refatorado para usar JsonParse helpers (parsing defensivo).
    return SeparationItemModel(
      codEmpresa: JsonParse.parseIntOr(json['CodEmpresa'], 0),
      codSepararEstoque: JsonParse.parseIntOr(json['CodSepararEstoque'], 0),
      item: JsonParse.parseStringOr(json['Item'], ''),
      sessionId: JsonParse.parseStringOr(json['SessionId'], ''),
      situacao:
          ExpeditionItemSituation.fromCode(JsonParse.parseStringOr(json['Situacao'], '')) ??
          ExpeditionItemSituation.pendente,
      codCarrinhoPercurso: JsonParse.parseIntOr(json['CodCarrinhoPercurso'], 0),
      itemCarrinhoPercurso: JsonParse.parseStringOr(json['ItemCarrinhoPercurso'], ''),
      codSeparador: JsonParse.parseIntOr(json['CodSeparador'], 0),
      nomeSeparador: JsonParse.parseStringOr(json['NomeSeparador'], ''),
      dataSeparacao: AppHelper.tryStringToDate(json['DataSeparacao']),
      horaSeparacao: JsonParse.parseStringOr(json['HoraSeparacao'], '00:00:00'),
      codProduto: JsonParse.parseIntOr(json['CodProduto'], 0),
      codUnidadeMedida: JsonParse.parseStringOr(json['CodUnidadeMedida'], ''),
      quantidade: AppHelper.stringToDouble(json['Quantidade']),
      quantityText: json['Quantidade']?.toString(),
      itemSolicitadoQE: json['ItemSolicitadoQE'] as String?,
    );
  }

  /// Factory method para criação segura com validação de schema
  /// Retorna um Result que pode ser sucesso ou falha
  static Result<SeparationItemModel> fromJsonSafe(Map<String, dynamic> json) {
    return safeCallSync(() => SeparationItemModel.fromJson(json));
  }

  Map<String, dynamic> toJson() {
    return {
      "CodEmpresa": codEmpresa,
      "CodSepararEstoque": codSepararEstoque,
      "Item": item,
      "SessionId": sessionId,
      "Situacao": situacao.code,
      "CodCarrinhoPercurso": codCarrinhoPercurso,
      "ItemCarrinhoPercurso": itemCarrinhoPercurso,
      "CodSeparador": codSeparador,
      "NomeSeparador": nomeSeparador,
      "DataSeparacao": dataSeparacao.toIso8601String(),
      "HoraSeparacao": horaSeparacao,
      "CodProduto": codProduto,
      "CodUnidadeMedida": codUnidadeMedida,
      "Quantidade": exactQuantity.wireValue,
    };
  }

  /// Retorna o código da situação
  String get situacaoCode => situacao.code;

  /// Retorna a descrição da situação
  String get situacaoDescription => situacao.description;

  bool sameReadingAs(SeparationItemModel other) =>
      this == other &&
      codCarrinhoPercurso == other.codCarrinhoPercurso &&
      itemCarrinhoPercurso == other.itemCarrinhoPercurso &&
      codProduto == other.codProduto &&
      codUnidadeMedida == other.codUnidadeMedida &&
      codSeparador == other.codSeparador &&
      sessionId == other.sessionId &&
      dataSeparacao == other.dataSeparacao &&
      horaSeparacao == other.horaSeparacao &&
      situacao == other.situacao &&
      itemSolicitadoQE == other.itemSolicitadoQE &&
      exactQuantity == other.exactQuantity;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SeparationItemModel &&
        other.codEmpresa == codEmpresa &&
        other.codSepararEstoque == codSepararEstoque &&
        other.item == item;
  }

  @override
  int get hashCode => codEmpresa.hashCode ^ codSepararEstoque.hashCode ^ item.hashCode;

  @override
  String toString() {
    return '''
      ExpedicaoSeparacaoItemModel(
        codEmpresa: $codEmpresa, 
        codSepararEstoque: $codSepararEstoque, 
        item: $item, 
        sessionId: $sessionId, 
        situacao: ${situacao.description}, 
        codCarrinhoPercurso: $codCarrinhoPercurso, 
        itemCarrinhoPercurso: $itemCarrinhoPercurso, 
        codSeparador: $codSeparador, 
        nomeSeparador: $nomeSeparador, 
        dataSeparacao: $dataSeparacao, 
        horaSeparacao: $horaSeparacao, 
        codProduto: $codProduto, 
        codUnidadeMedida: $codUnidadeMedida, 
        quantidade: $quantidade
    )''';
  }
}
