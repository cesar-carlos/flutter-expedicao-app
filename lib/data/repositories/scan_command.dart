import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';

typedef ScanPayload = Map<String, dynamic>;

bool validScanItem(Object? value) => value is String && value != '00000' && RegExp(r'^\d{5}$').hasMatch(value);

void validateScan(ScanPayload row) {
  const codes = ['CodEmpresa', 'CodSepararEstoque', 'CodCarrinhoPercurso', 'CodCarrinho', 'CodUsuario', 'CodProduto'];
  final unit = row['CodUnidadeMedida'];
  final quantity = row['Quantidade'];
  final operation = row['Operacao'];
  if (row.length != 10 ||
      codes.any((field) => row[field] is! int || row[field] <= 0) ||
      !validScanItem(row['ItemCarrinhoPercurso']) ||
      unit is! String ||
      unit.trim().isEmpty ||
      quantity is! String ||
      !RegExp(r'^(0|[1-9]\d{0,13})\.\d{4}$').hasMatch(quantity) ||
      !StockShortageQuantity.parse(quantity).isPositive ||
      operation is! String ||
      !RegExp(
        r'^[\da-f]{8}-[\da-f]{4}-4[\da-f]{3}-[89ab][\da-f]{3}-[\da-f]{12}$',
        caseSensitive: false,
      ).hasMatch(operation)) {
    throw DataFailure(code: 'SCAN_INVALID', message: 'Confira os dados da bipagem.');
  }
  if (codes.any((field) => row[field] > 2147483647) ||
      unit.length > 6 ||
      unit.trim() != unit ||
      RegExp(r'[\x00-\x1f]').hasMatch(unit)) {
    throw DataFailure(code: 'SCAN_OUT_OF_RANGE', message: 'Código ou unidade fora dos limites da bipagem.');
  }
}

class ScanCommand {
  const ScanCommand({this.socket});
  final Object? socket;

  Future<String> send(ScanPayload command, String session, void Function() beforeEmit) async =>
      (await _request(command, session, beforeEmit))!;

  Future<String?> resolve(ScanPayload command, String session, {Future<bool> Function()? validate}) =>
      _request(command, session, null, validate: validate);

  Future<String?> _request(
    ScanPayload command,
    String session,
    void Function()? beforeEmit, {
    Future<bool> Function()? validate,
  }) async {
    validateScan(command);
    final resolving = beforeEmit == null;
    final rows = await SocketRequestHelper.mutation<ScanPayload>(
      socket: socket,
      baseEvent: resolving ? 'separacao.item.bipar.resolver' : 'separacao.item.bipar',
      entityJson: command,
      singleElementList: true,
      expectedSession: session,
      validateAccess: validate,
      beforeEmit: beforeEmit,
      fromJson: (row) => row,
    );
    final row = rows.single;
    final item = row['Item'];
    final applied = resolving ? row['Aplicada'] : true;
    if (row.length != (resolving ? 12 : 11) ||
        !row.containsKey('Item') ||
        applied is! bool ||
        (applied ? !validScanItem(item) : item != null) ||
        command.entries.any((entry) {
          final value = row[entry.key];
          if (entry.key == 'Operacao') {
            return value is! String || value.toLowerCase() != entry.value.toString().toLowerCase();
          }
          return (entry.value is int && value is! int) || value != entry.value;
        })) {
      throw DataFailure(code: 'SCAN_UNCONFIRMED', message: 'Recibo da bipagem divergente.');
    }
    return item as String?;
  }
}
