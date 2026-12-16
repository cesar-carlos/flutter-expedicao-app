import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/core/utils/app_helper.dart';
import 'package:data7_expedicao/core/utils/json_parse_helpers.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/core/results/index.dart';

class SeparateItemModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final String item;
  final int? codSetorEstoque;
  final ExpeditionOrigem origem;
  final int codOrigem;
  final String? itemOrigem;
  final int codLocalArmazenagem;
  final int codProduto;
  final String codUnidadeMedida;
  final double quantidade;
  final String? quantityText;
  final String? physicalText;
  final String? shortageText;
  late final exactQuantity = StockShortageQuantity.parse(quantityText ?? quantidade.toString());
  late final exactPhysical = StockShortageQuantity.parse(physicalText ?? quantidadeSeparacao.toString());
  late final exactShortage = StockShortageQuantity.parse(shortageText ?? '0');
  StockShortageQuantity get available => exactQuantity.remainingAfter(exactPhysical).remainingAfter(exactShortage);
  final double quantidadeInterna;
  final double quantidadeExterna;
  final double quantidadeSeparacao;

  SeparateItemModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.item,
    this.codSetorEstoque,
    required this.origem,
    required this.codOrigem,
    this.itemOrigem,
    required this.codLocalArmazenagem,
    required this.codProduto,
    required this.codUnidadeMedida,
    required this.quantidade,
    this.quantityText,
    this.physicalText,
    this.shortageText,
    required this.quantidadeInterna,
    required this.quantidadeExterna,
    required this.quantidadeSeparacao,
  });

  SeparateItemModel copyWith({
    int? codEmpresa,
    int? codSepararEstoque,
    String? item,
    int? codSetorEstoque,
    ExpeditionOrigem? origem,
    int? codOrigem,
    String? itemOrigem,
    int? codLocalArmazenagem,
    int? codProduto,
    String? codUnidadeMedida,
    double? quantidade,
    double? quantidadeInterna,
    double? quantidadeExterna,
    double? quantidadeSeparacao,
  }) {
    return SeparateItemModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codSepararEstoque: codSepararEstoque ?? this.codSepararEstoque,
      item: item ?? this.item,
      codSetorEstoque: codSetorEstoque ?? this.codSetorEstoque,
      origem: origem ?? this.origem,
      codOrigem: codOrigem ?? this.codOrigem,
      itemOrigem: itemOrigem ?? this.itemOrigem,
      codLocalArmazenagem: codLocalArmazenagem ?? this.codLocalArmazenagem,
      codProduto: codProduto ?? this.codProduto,
      codUnidadeMedida: codUnidadeMedida ?? this.codUnidadeMedida,
      quantidade: quantidade ?? this.quantidade,
      quantityText: quantidade == null ? quantityText : null,
      physicalText: quantidadeSeparacao == null ? physicalText : null,
      shortageText: shortageText,
      quantidadeInterna: quantidadeInterna ?? this.quantidadeInterna,
      quantidadeExterna: quantidadeExterna ?? this.quantidadeExterna,
      quantidadeSeparacao: quantidadeSeparacao ?? this.quantidadeSeparacao,
    );
  }

  factory SeparateItemModel.fromJson(Map<String, dynamic> json) {
    // Refatorado para usar JsonParse helpers (mesmo padrao defensivo
    // do SeparateModel). Antes: campos non-nullable sem cast nem
    // fallback (json['CodEmpresa'] direto crashava se null).
    return SeparateItemModel(
      codEmpresa: JsonParse.parseIntOr(json['CodEmpresa'], 0),
      codSepararEstoque: JsonParse.parseIntOr(json['CodSepararEstoque'], 0),
      item: JsonParse.parseStringOr(json['Item'], ''),
      codSetorEstoque: JsonParse.parseInt(json['CodSetorEstoque']),
      origem: ExpeditionOrigem.fromCodeWithFallback(JsonParse.parseStringOr(json['Origem'], '')),
      codOrigem: JsonParse.parseIntOr(json['CodOrigem'], 0),
      itemOrigem: JsonParse.parseStringOrNull(json['ItemOrigem']),
      codLocalArmazenagem: JsonParse.parseIntOr(json['CodLocalArmazenagem'], 0),
      codProduto: JsonParse.parseIntOr(json['CodProduto'], 0),
      codUnidadeMedida: JsonParse.parseStringOr(json['CodUnidadeMedida'], ''),
      quantidade: AppHelper.stringToDouble(json['Quantidade']),
      quantityText: json['Quantidade']?.toString(),
      physicalText: json['QuantidadeSeparacao']?.toString(),
      shortageText: json['QuantidadeFaltaEstoque']?.toString(),
      quantidadeInterna: AppHelper.stringToDouble(json['QuantidadeInterna']),
      quantidadeExterna: AppHelper.stringToDouble(json['QuantidadeExterna']),
      quantidadeSeparacao: AppHelper.stringToDouble(json['QuantidadeSeparacao']),
    );
  }

  /// Factory method para criação segura com validação de schema
  /// Retorna um Result que pode ser sucesso ou falha
  static Result<SeparateItemModel> fromJsonSafe(Map<String, dynamic> json) {
    return safeCallSync(() => SeparateItemModel.fromJson(json));
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['CodEmpresa'] = codEmpresa;
    data['CodSepararEstoque'] = codSepararEstoque;
    data['Item'] = item;
    data['CodSetorEstoque'] = codSetorEstoque;
    data['Origem'] = origem.code;
    data['CodOrigem'] = codOrigem;
    data['ItemOrigem'] = itemOrigem;
    data['CodLocalArmazenagem'] = codLocalArmazenagem;
    data['CodProduto'] = codProduto;
    data['CodUnidadeMedida'] = codUnidadeMedida;
    data['Quantidade'] = exactQuantity.wireValue;
    data['QuantidadeInterna'] = quantidadeInterna.toStringAsFixed(4);
    data['QuantidadeExterna'] = quantidadeExterna.toStringAsFixed(4);
    data['QuantidadeSeparacao'] = exactPhysical.wireValue;
    if (shortageText != null) data['QuantidadeFaltaEstoque'] = exactShortage.wireValue;
    return data;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SeparateItemModel &&
        other.codEmpresa == codEmpresa &&
        other.codSepararEstoque == codSepararEstoque &&
        other.item == item;
  }

  @override
  int get hashCode => codEmpresa.hashCode ^ codSepararEstoque.hashCode ^ item.hashCode;

  @override
  String toString() {
    return '''
      ExpedicaoSepararItemModel(
        codEmpresa: $codEmpresa, 
        codSepararEstoque: $codSepararEstoque, 
        item: $item, 
        codSetorEstoque: $codSetorEstoque, 
        origem: ${origem.description} (${origem.code}), 
        codOrigem: $codOrigem, 
        itemOrigem: $itemOrigem, 
        codLocalArmazenagem: $codLocalArmazenagem, 
        codProduto: $codProduto, 
        codUnidadeMedida: $codUnidadeMedida, 
        quantidade: $quantidade, 
        quantidadeInterna: $quantidadeInterna, 
        quantidadeExterna: $quantidadeExterna, 
        quantidadeSeparacao: $quantidadeSeparacao
    )''';
  }
}
