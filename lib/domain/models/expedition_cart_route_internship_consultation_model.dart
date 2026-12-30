import 'package:data7_expedicao/core/utils/app_helper.dart';
import 'package:data7_expedicao/core/utils/json_parse_helpers.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/i_cart_stage.dart';
import 'package:data7_expedicao/core/results/index.dart';

class ExpeditionCartRouteInternshipConsultationModel implements ICartStage {
  @override
  final int codEmpresa;
  @override
  final int codCarrinhoPercurso;
  @override
  final String item;
  final int codPercursoEstagio;
  @override
  final ExpeditionOrigem origem;
  @override
  final int codOrigem;
  @override
  final ExpeditionSituation situacao;
  final Situation carrinhoAgrupador;
  final int? codCarrinhoAgrupador;
  final bool vinculoCOValido;
  @override
  final int codCarrinho;
  final String nomeCarrinho;
  final String codigoBarrasCarrinho;
  final Situation ativo;
  @override
  final int codUsuarioInicio;
  final String nomeUsuarioInicio;
  @override
  final DateTime dataInicio;
  @override
  final String horaInicio;
  final int? codUsuarioFinalizacao;
  final String? nomeUsuarioFinalizacao;
  final DateTime? dataFinalizacao;
  final String? horaFinalizacao;
  final int? codSetorEstoque;
  final String? nomeSetorEstoque;

  ExpeditionCartRouteInternshipConsultationModel({
    required this.codEmpresa,
    required this.codCarrinhoPercurso,
    required this.item,
    required this.codPercursoEstagio,
    required this.origem,
    required this.codOrigem,
    required this.situacao,
    required this.carrinhoAgrupador,
    this.codCarrinhoAgrupador,
    this.vinculoCOValido = false,
    required this.codCarrinho,
    required this.nomeCarrinho,
    required this.codigoBarrasCarrinho,
    required this.ativo,
    required this.codUsuarioInicio,
    required this.nomeUsuarioInicio,
    required this.dataInicio,
    required this.horaInicio,
    this.codUsuarioFinalizacao,
    this.nomeUsuarioFinalizacao,
    this.dataFinalizacao,
    this.horaFinalizacao,
    this.codSetorEstoque,
    this.nomeSetorEstoque,
  });

  ExpeditionCartRouteInternshipConsultationModel copyWith({
    int? codEmpresa,
    int? codCarrinhoPercurso,
    String? item,
    int? codPercursoEstagio,
    ExpeditionOrigem? origem,
    int? codOrigem,
    ExpeditionSituation? situacao,
    Situation? carrinhoAgrupador,
    int? codCarrinhoAgrupador,
    int? codCarrinho,
    String? nomeCarrinho,
    String? codigoBarrasCarrinho,
    Situation? ativo,
    int? codUsuarioInicio,
    String? nomeUsuarioInicio,
    DateTime? dataInicio,
    String? horaInicio,
    int? codUsuarioFinalizacao,
    String? nomeUsuarioFinalizacao,
    DateTime? dataFinalizacao,
    String? horaFinalizacao,
    int? codSetorEstoque,
    String? nomeSetorEstoque,
  }) {
    return ExpeditionCartRouteInternshipConsultationModel(
      codEmpresa: codEmpresa ?? this.codEmpresa,
      codCarrinhoPercurso: codCarrinhoPercurso ?? this.codCarrinhoPercurso,
      item: item ?? this.item,
      codPercursoEstagio: codPercursoEstagio ?? this.codPercursoEstagio,
      origem: origem ?? this.origem,
      codOrigem: codOrigem ?? this.codOrigem,
      situacao: situacao ?? this.situacao,
      carrinhoAgrupador: carrinhoAgrupador ?? this.carrinhoAgrupador,
      vinculoCOValido: vinculoCOValido,
      codCarrinhoAgrupador: codCarrinhoAgrupador ?? this.codCarrinhoAgrupador,
      codCarrinho: codCarrinho ?? this.codCarrinho,
      nomeCarrinho: nomeCarrinho ?? this.nomeCarrinho,
      codigoBarrasCarrinho: codigoBarrasCarrinho ?? this.codigoBarrasCarrinho,
      ativo: ativo ?? this.ativo,
      codUsuarioInicio: codUsuarioInicio ?? this.codUsuarioInicio,
      nomeUsuarioInicio: nomeUsuarioInicio ?? this.nomeUsuarioInicio,
      dataInicio: dataInicio ?? this.dataInicio,
      horaInicio: horaInicio ?? this.horaInicio,
      codUsuarioFinalizacao: codUsuarioFinalizacao ?? this.codUsuarioFinalizacao,
      nomeUsuarioFinalizacao: nomeUsuarioFinalizacao ?? this.nomeUsuarioFinalizacao,
      dataFinalizacao: dataFinalizacao ?? this.dataFinalizacao,
      horaFinalizacao: horaFinalizacao ?? this.horaFinalizacao,
      codSetorEstoque: codSetorEstoque ?? this.codSetorEstoque,
      nomeSetorEstoque: nomeSetorEstoque ?? this.nomeSetorEstoque,
    );
  }

  factory ExpeditionCartRouteInternshipConsultationModel.fromJson(Map<String, dynamic> json) {
    return ExpeditionCartRouteInternshipConsultationModel(
      codEmpresa: JsonParse.parseIntOr(json['CodEmpresa'], 0),
      codCarrinhoPercurso: JsonParse.parseIntOr(json['CodCarrinhoPercurso'], 0),
      item: JsonParse.parseStringOr(json['Item'], ''),
      codPercursoEstagio: JsonParse.parseIntOr(json['CodPercursoEstagio'], 0),
      origem: ExpeditionOrigem.fromCodeWithFallback(JsonParse.parseStringOr(json['Origem'], '')),
      codOrigem: JsonParse.parseIntOr(json['CodOrigem'], 0),
      situacao:
          ExpeditionSituation.fromCode(JsonParse.parseStringOr(json['Situacao'], '')) ??
          ExpeditionSituation.naoLocalizada,
      carrinhoAgrupador: Situation.fromCodeWithFallback(JsonParse.parseStringOr(json['CarrinhoAgrupador'], '')),
      vinculoCOValido:
          json['VinculoCOValido'] == 'S' &&
          const {'S', 'N'}.contains(json['CarrinhoAgrupador']) &&
          (json['CodCarrinhoAgrupador'] == null || json['CodCarrinhoAgrupador'] is int),
      codCarrinhoAgrupador: JsonParse.parseInt(json['CodCarrinhoAgrupador']),
      codCarrinho: JsonParse.parseIntOr(json['CodCarrinho'], 0),
      nomeCarrinho: JsonParse.parseStringOr(json['NomeCarrinho'], ''),
      codigoBarrasCarrinho: JsonParse.parseStringOr(json['CodigoBarrasCarrinho'], ''),
      ativo: Situation.fromCodeWithFallback(JsonParse.parseStringOr(json['Ativo'], '')),
      codUsuarioInicio: JsonParse.parseIntOr(json['CodUsuarioInicio'], 0),
      nomeUsuarioInicio: JsonParse.parseStringOr(json['NomeUsuarioInicio'], ''),
      dataInicio: AppHelper.tryStringToDateOrNull(json['DataInicio']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      horaInicio: JsonParse.parseStringOr(json['HoraInicio'], ''),
      codUsuarioFinalizacao: JsonParse.parseInt(json['CodUsuarioFinalizacao']),
      nomeUsuarioFinalizacao: JsonParse.parseStringOrNull(json['NomeUsuarioFinalizacao']),
      dataFinalizacao: AppHelper.tryStringToDateOrNull(json['DataFinalizacao']),
      horaFinalizacao: JsonParse.parseStringOrNull(json['HoraFinalizacao']),
      codSetorEstoque: JsonParse.parseInt(json['CodSetorEstoque']),
      nomeSetorEstoque: JsonParse.parseStringOrNull(json['NomeSetorEstoque']),
    );
  }

  /// Factory method para criação segura com validação de schema
  /// Retorna um Result que pode ser sucesso ou falha
  static Result<ExpeditionCartRouteInternshipConsultationModel> fromJsonSafe(Map<String, dynamic> json) {
    return safeCallSync(() => ExpeditionCartRouteInternshipConsultationModel.fromJson(json));
  }

  Map<String, dynamic> toJson() {
    return {
      'CodEmpresa': codEmpresa,
      'CodCarrinhoPercurso': codCarrinhoPercurso,
      'Item': item,
      'CodPercursoEstagio': codPercursoEstagio,
      'Origem': origem.code,
      'CodOrigem': codOrigem,
      'Situacao': situacao.code,
      'CarrinhoAgrupador': carrinhoAgrupador.code,
      'CodCarrinhoAgrupador': codCarrinhoAgrupador,
      'VinculoCOValido': vinculoCOValido ? 'S' : 'N',
      'CodCarrinho': codCarrinho,
      'NomeCarrinho': nomeCarrinho,
      'CodigoBarrasCarrinho': codigoBarrasCarrinho,
      'Ativo': ativo.code,
      'CodUsuarioInicio': codUsuarioInicio,
      'NomeUsuarioInicio': nomeUsuarioInicio,
      'DataInicio': dataInicio.toIso8601String(),
      'HoraInicio': horaInicio,
      'CodUsuarioFinalizacao': codUsuarioFinalizacao,
      'NomeUsuarioFinalizacao': nomeUsuarioFinalizacao,
      'DataFinalizacao': dataFinalizacao?.toIso8601String(),
      'HoraFinalizacao': horaFinalizacao,
      'CodSetorEstoque': codSetorEstoque,
      'NomeSetorEstoque': nomeSetorEstoque,
    };
  }

  /// Retorna o código da situação
  String get situacaoCode => situacao.code;

  /// Retorna a descrição da situação
  String get situacaoDescription => situacao.description;

  /// Retorna o código do status ativo
  String get ativoCode => ativo.code;

  /// Retorna a descrição do status ativo
  String get ativoDescription => ativo.description;

  /// Retorna o código da origem
  String get origemCode => origem.code;

  /// Retorna a descrição da origem
  String get origemDescription => origem.description;

  /// Retorna o código do carrinho agrupador
  String get carrinhoAgrupadorCode => carrinhoAgrupador.code;

  /// Retorna a descrição do carrinho agrupador
  String get carrinhoAgrupadorDescription => carrinhoAgrupador.description;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpeditionCartRouteInternshipConsultationModel &&
        other.codEmpresa == codEmpresa &&
        other.codCarrinhoPercurso == codCarrinhoPercurso &&
        other.item == item;
  }

  @override
  int get hashCode => codEmpresa.hashCode ^ codCarrinhoPercurso.hashCode ^ item.hashCode;

  @override
  String toString() {
    return '''
      ExpedicaoCarrinhoPercursoConsultaModel(
        codEmpresa: $codEmpresa, 
        codCarrinhoPercurso: $codCarrinhoPercurso, 
        item: $item, 
        codPercursoEstagio: $codPercursoEstagio, 
        origem: ${origem.description}, 
        codOrigem: $codOrigem, 
        situacao: ${situacao.description}, 
        carrinhoAgrupador: ${carrinhoAgrupador.description},
        codCarrinhoAgrupador: $codCarrinhoAgrupador,
        codCarrinho: $codCarrinho, 
        nomeCarrinho: $nomeCarrinho, 
        codigoBarrasCarrinho: $codigoBarrasCarrinho, 
        ativo: ${ativo.description}, 
        codUsuarioInicio: $codUsuarioInicio, 
        nomeUsuarioInicio: $nomeUsuarioInicio, 
        dataInicio: $dataInicio, 
        horaInicio: $horaInicio, 
        codUsuarioFinalizacao: $codUsuarioFinalizacao,
        nomeUsuarioFinalizacao: $nomeUsuarioFinalizacao,
        dataFinalizacao: $dataFinalizacao, 
        horaFinalizacao: $horaFinalizacao, 
        codSetorEstoque: $codSetorEstoque, 
        nomeSetorEstoque: $nomeSetorEstoque
    )''';
  }
}
