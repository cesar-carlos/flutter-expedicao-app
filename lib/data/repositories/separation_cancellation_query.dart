import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';

Future<CancellationStatus> queryCancellation(int company, int document, {Object? socket}) async {
  if (company <= 0 || document <= 0) throw const FormatException('Identificação da separação inválida.');
  final rows = await SocketRequestHelper.select<CancellationStatus>(
    baseEvent: 'separacao.cancelamento.consulta',
    queryBuilder: QueryBuilder()
      ..equals('CodEmpresa', company)
      ..equals('CodSepararEstoque', document),
    socket: socket,
    fromJson: CancellationStatus.parse,
  );
  if (rows.length != 1 || rows.single.company != company || rows.single.document != document) {
    throw const FormatException('Separação ausente, duplicada ou divergente.');
  }
  return rows.single;
}
