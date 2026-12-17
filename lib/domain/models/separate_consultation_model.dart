import 'package:data7_expedicao/core/utils/date_helper.dart';
import 'package:data7_expedicao/core/utils/string_utils.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/entity_type_model.dart';
import 'package:data7_expedicao/core/results/index.dart';

class SeparateConsultationModel {
  final int codEmpresa;
  final int codSepararEstoque;
  final ExpeditionOrigem origem;
  final int codOrigem;
  final int codTipoOperacaoExpedicao;
  final String nomeTipoOperacaoExpedicao;
  final ExpeditionSituation situacao;
  final EntityType tipoEntidade;
  final DateTime dataEmissao;
  final String horaEmissao;
  final int codEntidade;
  final String nomeEntidade;
  final int codPrioridade;
  final String nomePrioridade;
  final List<int> codSetoresEstoque;
  final List<int> codUsuariosSeparacao;
  final String? historico;
  final String? observacao;

  const SeparateConsultationModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    required this.origem,
    required this.codOrigem,
    required this.codTipoOperacaoExpedicao,
    required this.nomeTipoOperacaoExpedicao,
    required this.situacao,
    required this.tipoEntidade,
    required this.dataEmissao,
    required this.horaEmissao,
    required this.codEntidade,
    required this.nomeEntidade,
    required this.codPrioridade,
    required this.nomePrioridade,
    required this.codSetoresEstoque,
    required this.codUsuariosSeparacao,
    this.historico,
    this.observacao,
  });

  factory SeparateConsultationModel.fromJson(Map<String, dynamic> json) {
    // Bug RRRRRRRRRRR: try/catch que so fazia rethrow era code smell
    // (codigo morto). Removido — caller que precisa de controle deve
    // usar `fromJsonSafe` que retorna Result.
    //
    // Bug SSSSSSSSSSS: tornado defensivo `Origem` (era `as String` direto
    // que crashava se viesse null). Agora usa toString()/'' como
    // fallback (mesmo padrao dos campos Situacao e TipoEntidade abaixo).
    return SeparateConsultationModel(
      codEmpresa: json['CodEmpresa'] ?? 0,
      codSepararEstoque: json['CodSepararEstoque'] ?? 0,
      origem: ExpeditionOrigem.fromCodeWithFallback(json['Origem']?.toString() ?? ''),
      codOrigem: json['CodOrigem'] ?? 0,
      codTipoOperacaoExpedicao: json['CodTipoOperacaoExpedicao'] ?? 0,
      nomeTipoOperacaoExpedicao: json['NomeTipoOperacaoExpedicao'] ?? '',
      situacao: ExpeditionSituation.fromCode(json['Situacao']?.toString() ?? '') ?? ExpeditionSituation.naoLocalizada,
      tipoEntidade: EntityType.fromCode(json['TipoEntidade']?.toString() ?? '') ?? EntityType.cliente,
      dataEmissao: DateHelper.tryStringToDate(json['DataEmissao']),
      horaEmissao: json['HoraEmissao'] ?? '',
      codEntidade: json['CodEntidade'] ?? 0,
      nomeEntidade: json['NomeEntidade'] ?? '',
      codPrioridade: json['CodPrioridade'] ?? 0,
      nomePrioridade: json['NomePrioridade'] ?? '',
      codSetoresEstoque: StringUtils.parseCommaSeparatedInts(json['CodSetoresEstoque']),
      codUsuariosSeparacao: StringUtils.parseCommaSeparatedInts(json['CodUsuariosSeparacao']),
      historico: json['Historico'],
      observacao: json['Observacao'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'CodEmpresa': codEmpresa,
      'CodSepararEstoque': codSepararEstoque,
      'Origem': origem.code,
      'CodOrigem': codOrigem,
      'CodTipoOperacaoExpedicao': codTipoOperacaoExpedicao,
      'NomeTipoOperacaoExpedicao': nomeTipoOperacaoExpedicao,
      'Situacao': situacao.code,
      'TipoEntidade': tipoEntidade.code,
      'DataEmissao': dataEmissao.toIso8601String(),
      'HoraEmissao': horaEmissao,
      'CodEntidade': codEntidade,
      'NomeEntidade': nomeEntidade,
      'CodPrioridade': codPrioridade,
      'NomePrioridade': nomePrioridade,
      'CodSetoresEstoque': codSetoresEstoque.isEmpty ? null : codSetoresEstoque.join(','),
      'CodUsuariosSeparacao': codUsuariosSeparacao.isEmpty ? null : codUsuariosSeparacao.join(','),
      'Historico': historico,
      'Observacao': observacao,
    };
  }

  static Result<SeparateConsultationModel> fromJsonSafe(Map<String, dynamic> json) {
    return safeCallSync(() => SeparateConsultationModel.fromJson(json));
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SeparateConsultationModel &&
        other.codSepararEstoque == codSepararEstoque &&
        other.codEmpresa == codEmpresa;
  }

  @override
  int get hashCode => codSepararEstoque.hashCode ^ codEmpresa.hashCode;

  String get tipoEntidadeCode => tipoEntidade.code;

  String get tipoEntidadeDescription => tipoEntidade.description;

  @override
  String toString() {
    return 'SeparateConsultationModel(codSepararEstoque: $codSepararEstoque, origem: ${origem.description}, situacao: ${situacao.description}, tipoEntidade: ${tipoEntidade.description}, nomeEntidade: $nomeEntidade, codSetoresEstoque: $codSetoresEstoque, codUsuariosSeparacao: $codUsuariosSeparacao, historico: $historico, observacao: $observacao, dataEmissao: $dataEmissao, horaEmissao: $horaEmissao, codEntidade: $codEntidade, codPrioridade: $codPrioridade)';
  }
}
