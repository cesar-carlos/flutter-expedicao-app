import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';

class StockShortageRepository implements IStockShortageRepository {
  final dynamic socket;
  StockShortageRepository({this.socket});

  static String _string(Map<String, dynamic> data, String key, {String? pattern}) {
    final value = data[key];
    if (value is! String || value.isEmpty || (pattern != null && !RegExp(pattern).hasMatch(value))) {
      throw StockShortageFailure('Resposta da falta inválida: $key.');
    }
    return value;
  }

  static int _integer(Map<String, dynamic> data, String key, {bool zero = false}) {
    final value = data[key];
    if (value is! int || value < (zero ? 0 : 1)) throw StockShortageFailure('Resposta da falta inválida: $key.');
    return value;
  }

  static Map<String, dynamic> _single(List<Map<String, dynamic>> rows) {
    if (rows.length != 1) throw const StockShortageFailure('Resposta da falta deve identificar exatamente uma linha.');
    return rows.single;
  }

  static void _match(Map<String, dynamic> data, Map<String, dynamic> expected, Iterable<String> keys) {
    for (final key in keys) {
      if (data[key] != expected[key]) throw StockShortageFailure('Resposta da falta não corresponde ao pedido: $key.');
    }
  }

  @override
  Future<Result<StockShortageContext>> context(
    StockShortageLine line, {
    required int user,
    required int sector,
    required bool correction,
  }) async {
    try {
      final query = QueryBuilder();
      for (final field in {...line.fields, 'CodUsuario': user, 'CodSetorEstoqueUsuario': sector}.entries) {
        query.equals(field.key, field.value);
      }
      final data = _single(
        await SocketRequestHelper.select<Map<String, dynamic>>(
          baseEvent: correction ? 'separacao.falta.correcao.contexto' : 'separacao.falta.contexto',
          queryBuilder: query,
          fromJson: (data) => data,
          socket: socket,
        ),
      );
      _match(data, line.fields, line.fields.keys);
      final reason = data['Motivo'];
      if (reason != null && (reason is! String || reason.length > 1000)) {
        throw const StockShortageFailure('Resposta da falta inválida: Motivo.');
      }
      final correctionFields = <String, dynamic>{};
      if (correction) {
        correctionFields.addAll({
          'Ocorrencia': _string(
            data,
            'Ocorrencia',
            pattern: r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ),
          'ItemMarca': _string(data, 'ItemMarca', pattern: r'^\d{5}$'),
          'CodCarrinho': _integer(data, 'CodCarrinho'),
          'CodCarrinhoPercurso': _integer(data, 'CodCarrinhoPercurso'),
          'ItemCarrinhoPercurso': _string(data, 'ItemCarrinhoPercurso', pattern: r'^\d{5}$'),
        });
      }
      return Success(
        StockShortageContext(
          reason: reason as String?,
          markVersion: correction && data['VersaoQuebra'] is String ? data['VersaoQuebra'] as String : null,
          line: line,
          revision: _string(data, 'Revisao', pattern: r'^[a-f0-9]{64}$'),
          description: data['DescricaoProduto'] is String ? data['DescricaoProduto'] as String : '',
          unit: _string(data, 'CodUnidadeMedida'),
          product: _integer(data, 'CodProduto'),
          location: _integer(data, 'Local', zero: true),
          demand: StockShortageQuantity.parse(_string(data, 'Demanda')),
          physical: StockShortageQuantity.parse(_string(data, 'Fisico')),
          shortage: StockShortageQuantity.parse(_string(data, 'Falta')),
          correctionFields: correctionFields,
        ),
      );
    } catch (error, stack) {
      final failure = AppFailure.fromCaught(error);
      return Failure(
        StockShortageFailure(
          failure.message,
          code: failure.code ?? 'CONTEXT_ERROR',
          cause: (error: error, stack: stack),
        ),
      );
    }
  }

  @override
  Future<Result<bool>> resolve(StockShortageCommand command, {bool Function()? allowed}) async {
    try {
      if (!const {'separacao.falta.registro', 'separacao.falta.correcao'}.contains(command.event)) {
        throw const StockShortageFailure('Operação de falta desconhecida.');
      }
      final data = _single(
        await SocketRequestHelper.mutation<Map<String, dynamic>>(
          baseEvent: '${command.event}.resolver',
          beforeEmit: () {
            if (allowed?.call() == false) throw const StockShortageFailure('Sessão alterada. Reabra a falta.');
          },
          singleElementList: true,
          entityJson: command.payload,
          fromJson: (row) => row,
          socket: socket,
        ),
      );
      final applied = data['Aplicada'];
      final uuid = data['Operacao'];
      if (data.length != 5 ||
          applied is! bool ||
          uuid is! String ||
          uuid.toLowerCase() != command.payload['Operacao'].toString().toLowerCase() ||
          data['CodEmpresa'] is! int ||
          data['CodSepararEstoque'] is! int ||
          data['Item'] is! String) {
        throw const StockShortageFailure('Resposta da verificação de falta inválida.');
      }
      _match(data, command.payload, ['CodEmpresa', 'CodSepararEstoque', 'Item']);
      return Success(applied);
    } catch (error, stack) {
      return Failure(
        StockShortageFailure(
          'Não foi possível verificar a falta. Confira a conexão e consulte novamente.',
          cause: (error: error, stack: stack),
        ),
      );
    }
  }

  @override
  Future<Result<Map<String, dynamic>>> execute(StockShortageCommand command) async {
    var emitting = false;
    try {
      final data = _single(
        await SocketRequestHelper.mutation<Map<String, dynamic>>(
          baseEvent: command.event,
          singleElementList: true,
          expectedSession: command.payload['SessionId'] as String?,
          beforeEmit: () => emitting = true,
          entityJson: command.payload,
          fromJson: (data) => data,
          socket: socket,
        ),
      );
      _match(data, command.payload, ['CodEmpresa', 'CodSepararEstoque', 'Item', 'Operacao']);
      _string(
        data,
        'Ocorrencia',
        pattern: r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      );
      if (command.payload.containsKey('Ocorrencia')) _match(data, command.payload, ['Ocorrencia']);
      if (StockShortageQuantity.parse(_string(data, 'Falta')) !=
          StockShortageQuantity.parse(command.payload['Total'] as String)) {
        throw const StockShortageFailure('Total confirmado diferente do enviado.');
      }
      return Success(data);
    } catch (error, stack) {
      if (!emitting) return Failure(StockShortageNotSent((error: error, stack: stack)));
      final failure = AppFailure.fromCaught(error);
      return Failure(
        StockShortageFailure(failure.message, code: failure.code ?? 'UNCONFIRMED', cause: (error: error, stack: stack)),
      );
    }
  }
}
