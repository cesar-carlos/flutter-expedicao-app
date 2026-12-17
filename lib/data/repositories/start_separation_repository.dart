import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/repositories/i_start_separation_repository.dart';

class StartSeparationRepository implements IStartSeparationRepository {
  final dynamic socket;
  const StartSeparationRepository({this.socket});
  @override
  Future<int> start({
    required int company,
    required int document,
    required int user,
    required int sector,
    required Future<bool> Function() validateAccess,
  }) async {
    final keys = {'CodEmpresa': company, 'CodSepararEstoque': document, 'CodUsuario': user, 'CodSetorEstoque': sector};
    final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
      baseEvent: 'separacao.iniciar',
      entityJson: keys,
      singleElementList: true,
      validateAccess: validateAccess,
      socket: socket,
      fromJson: (row) => row,
    );
    if (rows.length != 1) throw const FormatException('Recibo de início ausente ou duplicado.');
    final row = rows.single;
    final route = row['CodCarrinhoPercurso'];
    if (row.length != 6 ||
        route is! int ||
        route <= 0 ||
        row['Situacao'] != 'SEPARANDO' ||
        keys.entries.any((key) => row[key.key] is! int || row[key.key] != key.value)) {
      throw const FormatException('Recibo de início divergente.');
    }
    return route;
  }
}
