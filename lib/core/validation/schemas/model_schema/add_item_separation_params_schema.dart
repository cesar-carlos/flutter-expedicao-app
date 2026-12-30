import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:zard/zard.dart';

import 'package:data7_expedicao/core/validation/schemas/common_schemas.dart';
import 'package:data7_expedicao/core/results/index.dart';

class AddItemSeparationParamsSchema {
  AddItemSeparationParamsSchema._();

  static final schema = z
      .map({
        'CodEmpresa': CommonSchemas.integerSchema,
        'CodSepararEstoque': CommonSchemas.integerSchema,
        'SessionId': CommonSchemas.sessionIdSchema,
        'CodCarrinhoPercurso': CommonSchemas.integerSchema,
        'ItemCarrinhoPercurso': CommonSchemas.itemIdSchema,
        'ItemSepararEstoque': CommonSchemas.itemIdSchema,
        'CodSeparador': CommonSchemas.integerSchema,
        'NomeSeparador': CommonSchemas.nonEmptyStringSchema,
        'CodProduto': CommonSchemas.integerSchema,
        'CodUnidadeMedida': CommonSchemas.nonEmptyStringSchema,
        'Quantidade': z.double().min(0.0001, message: 'Quantidade deve ser maior que zero'),
        'Observacao': CommonSchemas.optionalStringSchema,
      })
      .refine((value) {
        try {
          return StockShortageQuantity.parse(value['Quantidade'].toString()).isPositive;
        } on StockShortageQuantityFailure {
          return false;
        }
      }, message: 'Quantidade deve ter até 14 inteiros e 4 casas decimais');

  static Map<String, dynamic> validate(Map<String, dynamic> data) {
    try {
      return schema.parse(data);
    } catch (e) {
      throw 'Erro na validação dos parâmetros de adição de item: $e';
    }
  }

  static Result<Map<String, dynamic>> safeValidate(Map<String, dynamic> data) {
    return safeCallSync(() => validate(data));
  }
}
