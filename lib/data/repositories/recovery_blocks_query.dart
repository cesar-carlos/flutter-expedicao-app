import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/recovery_blocks.dart';

Future<RecoveryBlocks> queryRecoveryBlocks(int company, int document, {Object? socket}) async {
  if (!RecoveryBlocks.validId(company) || !RecoveryBlocks.validId(document)) {
    throw const FormatException('Separação inválida.');
  }
  final rows = await SocketRequestHelper.select<RecoveryBlocks>(
    baseEvent: 'separacao.carrinho.recuperar.bloqueios',
    queryBuilder: QueryBuilder()
      ..equals('CodEmpresa', company)
      ..equals('CodSepararEstoque', document),
    socket: socket,
    fromJson: (row) => RecoveryBlocks.parse(row, company, document),
  );
  if (rows.length != 1) throw const FormatException('Separação ausente ou duplicada.');
  return rows.single;
}
