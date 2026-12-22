import 'dart:convert';

import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/core/utils/json_parse_helpers.dart';
import 'package:data7_expedicao/core/validation/schemas/model_schema/system_qrcode_data_schema.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:result_dart/result_dart.dart';

class SystemQRCodeData {
  final int codUsuario;
  final String nomeUsuario;
  final String senhaUsuario;
  final String ativo;
  final int codEmpresa;
  final String nomeEmpresa;
  final int? codVendedor;
  final String? nomeVendedor;
  final int? codLocalArmazenagem;
  final String? nomeLocalArmazenagem;
  final String? codContaFinanceira;
  final String? nomeContaFinanceira;
  final String? nomeCaixaOperador;
  final int? codSetorEstoque;
  final String? nomeSetorEstoque;
  final String permiteSepararForaSequencia;
  final String visualizaTodasSeparacoes;
  final int? codSetorConferencia;
  final String? nomeSetorConferencia;
  final String permiteConferirForaSequencia;
  final String visualizaTodasConferencias;
  final int? codSetorArmazenagem;
  final String? nomeSetorArmazenagem;
  final String permiteArmazenarForaSequencia;
  final String visualizaTodasArmazenagem;
  final String editaCarrinhoOutroUsuario;
  final String salvaCarrinhoOutroUsuario;
  final String excluiCarrinhoOutroUsuario;
  final String expedicaoEntregaBalcaoPreVenda;

  const SystemQRCodeData({
    required this.codUsuario,
    required this.nomeUsuario,
    required this.senhaUsuario,
    required this.ativo,
    required this.codEmpresa,
    required this.nomeEmpresa,
    this.codVendedor,
    this.nomeVendedor,
    this.codLocalArmazenagem,
    this.nomeLocalArmazenagem,
    this.codContaFinanceira,
    this.nomeContaFinanceira,
    this.nomeCaixaOperador,
    this.codSetorEstoque,
    this.nomeSetorEstoque,
    required this.permiteSepararForaSequencia,
    required this.visualizaTodasSeparacoes,
    this.codSetorConferencia,
    this.nomeSetorConferencia,
    required this.permiteConferirForaSequencia,
    required this.visualizaTodasConferencias,
    this.codSetorArmazenagem,
    this.nomeSetorArmazenagem,
    required this.permiteArmazenarForaSequencia,
    required this.visualizaTodasArmazenagem,
    required this.editaCarrinhoOutroUsuario,
    required this.salvaCarrinhoOutroUsuario,
    required this.excluiCarrinhoOutroUsuario,
    required this.expedicaoEntregaBalcaoPreVenda,
  });

  factory SystemQRCodeData.fromJson(Map<String, dynamic> json) {
    String flag(String key) => JsonParse.parseStringOr(json[key], 'N');

    return SystemQRCodeData(
      codUsuario: JsonParse.parseIntOr(json['CodUsuario'], 0),
      nomeUsuario: JsonParse.parseStringOr(json['NomeUsuario'], ''),
      senhaUsuario: JsonParse.parseStringOr(json['SenhaUsuario'], ''),
      ativo: JsonParse.parseStringOr(json['Ativo'], 'S'),
      codEmpresa: JsonParse.parseIntOr(json['CodEmpresa'], 0),
      nomeEmpresa: JsonParse.parseStringOr(json['NomeEmpresa'], ''),
      codVendedor: JsonParse.parseInt(json['CodVendedor']),
      nomeVendedor: JsonParse.parseStringOrNull(json['NomeVendedor']),
      codLocalArmazenagem: JsonParse.parseInt(json['CodLocalArmazenagem']),
      nomeLocalArmazenagem: JsonParse.parseStringOrNull(json['NomeLocalArmazenagem']),
      codContaFinanceira: JsonParse.parseStringOrNull(json['CodContaFinanceira']),
      nomeContaFinanceira: JsonParse.parseStringOrNull(json['NomeContaFinanceira']),
      nomeCaixaOperador: JsonParse.parseStringOrNull(json['NomeCaixaOperador']),
      codSetorEstoque: JsonParse.parseInt(json['CodSetorEstoque']),
      nomeSetorEstoque: JsonParse.parseStringOrNull(json['NomeSetorEstoque']),
      permiteSepararForaSequencia: flag('PermiteSepararForaSequencia'),
      visualizaTodasSeparacoes: flag('VisualizaTodasSeparacoes'),
      codSetorConferencia: JsonParse.parseInt(json['CodSetorConferencia']),
      nomeSetorConferencia: JsonParse.parseStringOrNull(json['NomeSetorConferencia']),
      permiteConferirForaSequencia: flag('PermiteConferirForaSequencia'),
      visualizaTodasConferencias: flag('VisualizaTodasConferencias'),
      codSetorArmazenagem: JsonParse.parseInt(json['CodSetorArmazenagem']),
      nomeSetorArmazenagem: JsonParse.parseStringOrNull(json['NomeSetorArmazenagem']),
      permiteArmazenarForaSequencia: flag('PermiteArmazenarForaSequencia'),
      visualizaTodasArmazenagem: flag('VisualizaTodasArmazenagem'),
      editaCarrinhoOutroUsuario: flag('EditaCarrinhoOutroUsuario'),
      salvaCarrinhoOutroUsuario: flag('SalvaCarrinhoOutroUsuario'),
      excluiCarrinhoOutroUsuario: flag('ExcluiCarrinhoOutroUsuario'),
      expedicaoEntregaBalcaoPreVenda: flag('ExpedicaoEntregaBalcaoPreVenda'),
    );
  }

  static Result<SystemQRCodeData> fromQRCodeString(String qrCodeContent) {
    try {
      final content = qrCodeContent.trim();
      final jsonText = content.startsWith('{') ? content : utf8.decode(base64Decode(content));
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map) {
        return Failure(ValidationFailure(message: 'QR Code com formato JSON inválido: esperado objeto JSON'));
      }

      final json = Map<String, dynamic>.from(decoded);
      final missingFields = <String>[];
      const requiredFields = ['CodUsuario', 'NomeUsuario', 'SenhaUsuario', 'CodEmpresa'];

      for (final field in requiredFields) {
        if (!json.containsKey(field) || json[field] == null) {
          missingFields.add(field);
        }
      }

      if (missingFields.isNotEmpty) {
        return Failure(
          ValidationFailure(message: 'QR Code inválido: campos obrigatórios ausentes: ${missingFields.join(', ')}'),
        );
      }

      bool isCode(Object? value) => value is int && value > 0 && value <= 2147483647;
      final name = json['NomeUsuario'];
      final password = json['SenhaUsuario'];
      if (!isCode(json['CodEmpresa']) ||
          !isCode(json['CodUsuario']) ||
          name is! String ||
          name.trim().isEmpty ||
          name.trim().length > 30 ||
          password is! String ||
          password.trim().isEmpty ||
          password.length < 4 ||
          password.length > 20 ||
          (json.containsKey('Ativo') && json['Ativo'] != 'S')) {
        return Failure(const ValidationFailure(message: 'Dados de acesso inválidos. Solicite um novo QR Code no ERP.'));
      }

      final data = SystemQRCodeData.fromJson(json);
      final validationResult = SystemQRCodeDataSchema.safeValidate(data.toMap());
      if (validationResult.isError()) {
        // O erro do schema pode conter o valor da senha.
        return Failure(const ValidationFailure(message: 'Dados de acesso inválidos. Solicite um novo QR Code no ERP.'));
      }

      return Success(data);
    } on FormatException {
      return Failure(
        const ValidationFailure(
          message: 'QR Code com formato JSON inválido. Use JSON direto ou Base64 de JSON em UTF-8.',
        ),
      );
    } catch (_) {
      return Failure(const ValidationFailure(message: 'Erro ao processar o QR Code. Confira o cadastro no ERP.'));
    }
  }

  @Deprecated('Use os dados autoritativos carregados de /usuarios para sessao autenticada final.')
  UserSystemModel toUserSystemModel() {
    return UserSystemModel.fromJson({
      'CodUsuario': codUsuario,
      'NomeUsuario': nomeUsuario,
      'Ativo': ativo,
      'CodEmpresa': codEmpresa,
      'NomeEmpresa': nomeEmpresa,
      'CodVendedor': codVendedor,
      'NomeVendedor': nomeVendedor,
      'CodLocalArmazenagem': codLocalArmazenagem,
      'NomeLocalArmazenagem': nomeLocalArmazenagem,
      'CodContaFinanceira': codContaFinanceira,
      'NomeContaFinanceira': nomeContaFinanceira,
      'NomeCaixaOperador': nomeCaixaOperador,
      'CodSetorEstoque': codSetorEstoque,
      'NomeSetorEstoque': nomeSetorEstoque,
      'PermiteSepararForaSequencia': permiteSepararForaSequencia,
      'VisualizaTodasSeparacoes': visualizaTodasSeparacoes,
      'CodSetorConferencia': codSetorConferencia,
      'NomeSetorConferencia': nomeSetorConferencia,
      'PermiteConferirForaSequencia': permiteConferirForaSequencia,
      'VisualizaTodasConferencias': visualizaTodasConferencias,
      'CodSetorArmazenagem': codSetorArmazenagem,
      'NomeSetorArmazenagem': nomeSetorArmazenagem,
      'PermiteArmazenarForaSequencia': permiteArmazenarForaSequencia,
      'VisualizaTodasArmazenagem': visualizaTodasArmazenagem,
      'EditaCarrinhoOutroUsuario': editaCarrinhoOutroUsuario,
      'SalvaCarrinhoOutroUsuario': salvaCarrinhoOutroUsuario,
      'ExcluiCarrinhoOutroUsuario': excluiCarrinhoOutroUsuario,
      'ExpedicaoEntregaBalcaoPreVenda': expedicaoEntregaBalcaoPreVenda,
    });
  }

  Map<String, dynamic> toMap() {
    return {
      'CodUsuario': codUsuario,
      'NomeUsuario': nomeUsuario,
      'SenhaUsuario': senhaUsuario,
      'Ativo': ativo,
      'CodEmpresa': codEmpresa,
      'NomeEmpresa': nomeEmpresa,
      'PermiteSepararForaSequencia': permiteSepararForaSequencia,
      'VisualizaTodasSeparacoes': visualizaTodasSeparacoes,
      'PermiteConferirForaSequencia': permiteConferirForaSequencia,
      'VisualizaTodasConferencias': visualizaTodasConferencias,
      'PermiteArmazenarForaSequencia': permiteArmazenarForaSequencia,
      'VisualizaTodasArmazenagem': visualizaTodasArmazenagem,
      'EditaCarrinhoOutroUsuario': editaCarrinhoOutroUsuario,
      'SalvaCarrinhoOutroUsuario': salvaCarrinhoOutroUsuario,
      'ExcluiCarrinhoOutroUsuario': excluiCarrinhoOutroUsuario,
      'ExpedicaoEntregaBalcaoPreVenda': expedicaoEntregaBalcaoPreVenda,
    };
  }

  @override
  String toString() {
    return 'SystemQRCodeData(codUsuario: $codUsuario, nomeUsuario: $nomeUsuario, codEmpresa: $codEmpresa, nomeEmpresa: $nomeEmpresa)';
  }
}
