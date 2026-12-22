import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';

void main() {
  group('SystemQRCodeData.fromQRCodeString', () {
    String encode(String json) => base64Encode(utf8.encode(json));

    test('interpreta as 21 chaves do ERP em Base64 UTF-8 e em JSON direto', () {
      final json = jsonEncode({
        'CodEmpresa': 1,
        'CodUsuario': 123,
        'NomeUsuario': 'João da Silva',
        'SenhaUsuario': 'Ação1234',
        'Ativo': 'S',
        'NomeEmpresa': 'Expedição de Produtos',
        'CodContaFinanceira': '0001',
        'NomeContaFinanceira': 'Conta de Teste',
        'NomeCaixaOperador': 'Caixa Sul',
        'CodSetorConferencia': 3,
        'NomeSetorConferencia': 'Conferência',
        'PermiteSepararForaSequencia': 'S',
        'VisualizaTodasSeparacoes': 'S',
        'PermiteConferirForaSequencia': 'N',
        'VisualizaTodasConferencias': 'N',
        'PermiteArmazenarForaSequencia': 'S',
        'VisualizaTodasArmazenagem': 'N',
        'EditaCarrinhoOutroUsuario': 'N',
        'SalvaCarrinhoOutroUsuario': 'N',
        'ExcluiCarrinhoOutroUsuario': 'N',
        'ExpedicaoEntregaBalcaoPreVenda': 'S',
      });
      final encoded = encode(json);
      expect(encoded, hasLength(856));

      for (final payload in [json, encoded]) {
        final result = SystemQRCodeData.fromQRCodeString('  $payload\r\n');

        expect(result.isSuccess(), isTrue);
        final user = result.getOrNull()!;
        expect(user.codEmpresa, 1);
        expect(user.codUsuario, 123);
        expect(user.nomeUsuario, 'João da Silva');
        expect(user.senhaUsuario, 'Ação1234');
        expect(user.codContaFinanceira, '0001');
        expect(user.codSetorEstoque, isNull);
        expect(user.codSetorConferencia, 3);
        expect(user.nomeSetorConferencia, 'Conferência');
        expect(user.permiteSepararForaSequencia, 'S');
        expect(user.editaCarrinhoOutroUsuario, 'N');
      }
    });

    const valid = '{"CodUsuario":123,"NomeUsuario":"Maria","SenhaUsuario":"teste123","CodEmpresa":1}';
    final invalidUtf8 = utf8.encode(valid)..[valid.indexOf('Maria')] = 0xff;
    for (final entry in {
      'Base64 corrompido': '${encode(valid)}%',
      'UTF-8 inválido dentro do nome': base64Encode(invalidUtf8),
      'JSON truncado': encode(valid.substring(0, valid.length - 1)),
      'lista em vez de objeto': encode('[$valid]'),
      'dupla codificação': encode(encode(valid)),
    }.entries) {
      test('rejeita ${entry.key} sem expor o conteúdo', () {
        final failure = SystemQRCodeData.fromQRCodeString(entry.value).exceptionOrNull();

        expect(failure, isA<ValidationFailure>());
        expect(failure.toString(), isNot(contains('teste123')));
        expect(failure.toString(), isNot(contains(entry.value)));
      });
    }

    for (final entry in {
      'empresa ausente': valid.replaceFirst(',"CodEmpresa":1', ''),
      'operador inválido': valid.replaceFirst('"CodUsuario":123', '"CodUsuario":0'),
      'senha curta': valid.replaceFirst('teste123', 'abc'),
    }.entries) {
      test('aplica a mesma validação para ${entry.key} em ambos os formatos', () {
        final direct = SystemQRCodeData.fromQRCodeString(entry.value).exceptionOrNull();
        final encoded = SystemQRCodeData.fromQRCodeString(encode(entry.value)).exceptionOrNull();

        expect(direct, isA<ValidationFailure>());
        expect(encoded, isA<ValidationFailure>());
        expect((encoded as ValidationFailure).message, (direct as ValidationFailure).message);
        expect(encoded.message, isNot(contains('abc')));
        expect(encoded.message, isNot(contains('teste123')));
      });
    }

    for (final (field, value) in <(String, Object?)>[
      ('CodEmpresa', 1.9),
      ('CodUsuario', 123.7),
      ('CodUsuario', '123'),
      ('CodEmpresa', true),
      ('SenhaUsuario', 1234),
      ('SenhaUsuario', 'x' * 21),
      ('SenhaUsuario', '    '),
      ('NomeUsuario', 123),
      ('NomeUsuario', 'x' * 31),
      ('Ativo', 'N'),
      ('Ativo', null),
    ]) {
      test('rejeita $field inválido com tipo ${value.runtimeType} e tamanho ${value.toString().length}', () {
        final payload = jsonEncode({...jsonDecode(valid) as Map<String, dynamic>, field: value});
        for (final text in [payload, encode(payload)]) {
          expect(SystemQRCodeData.fromQRCodeString(text).isError(), true);
        }
      });
    }

    test('retorna sucesso quando JSON contem os campos obrigatorios', () {
      const qrCodeContent = '{"CodUsuario":123,"NomeUsuario":"Maria","SenhaUsuario":"1234","CodEmpresa":1}';

      final result = SystemQRCodeData.fromQRCodeString(qrCodeContent);

      expect(result.isSuccess(), isTrue);
      final data = result.getOrNull()!;
      expect(data.codUsuario, equals(123));
      expect(data.nomeUsuario, equals('Maria'));
      expect(data.senhaUsuario, equals('1234'));
      expect(data.codEmpresa, equals(1));
    });

    test('retorna falha quando CodEmpresa esta ausente', () {
      const qrCodeContent = '{"CodUsuario":123,"NomeUsuario":"Maria","SenhaUsuario":"1234"}';

      final result = SystemQRCodeData.fromQRCodeString(qrCodeContent);

      final failure = result.exceptionOrNull() as ValidationFailure?;
      expect(failure, isNotNull);
      expect(failure!.message, contains('CodEmpresa'));
    });

    test('retorna falha quando JSON eh invalido', () {
      const qrCodeContent = '{"CodUsuario":123,';

      final result = SystemQRCodeData.fromQRCodeString(qrCodeContent);

      final failure = result.exceptionOrNull() as ValidationFailure?;
      expect(failure, isNotNull);
      expect(failure!.message, contains('formato JSON inválido'));
    });

    test('aplica defaults nos flags opcionais ausentes', () {
      const qrCodeContent = '''
      {
        "CodUsuario": 123,
        "NomeUsuario": "Maria",
        "SenhaUsuario": "1234",
        "CodEmpresa": 1,
        "NomeEmpresa": "Empresa Teste"
      }
      ''';

      final result = SystemQRCodeData.fromQRCodeString(qrCodeContent);

      expect(result.isSuccess(), isTrue);
      final data = result.getOrNull()!;
      expect(data.permiteSepararForaSequencia, equals('N'));
      expect(data.visualizaTodasSeparacoes, equals('N'));
      expect(data.permiteConferirForaSequencia, equals('N'));
      expect(data.visualizaTodasConferencias, equals('N'));
      expect(data.permiteArmazenarForaSequencia, equals('N'));
      expect(data.visualizaTodasArmazenagem, equals('N'));
      expect(data.editaCarrinhoOutroUsuario, equals('N'));
      expect(data.salvaCarrinhoOutroUsuario, equals('N'));
      expect(data.excluiCarrinhoOutroUsuario, equals('N'));
      expect(data.expedicaoEntregaBalcaoPreVenda, equals('N'));
    });
  });
}
