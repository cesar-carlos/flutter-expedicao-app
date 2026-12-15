import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separation_finalization.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';

class SeparationFinalizationRepository implements ISeparationFinalizationRepository {
  SeparationFinalizationRepository({this.socket});
  final dynamic socket;
  @override
  String? get session => socket == null ? SocketConfig.sessionId : socket.id as String?;

  @override
  Future<SeparationFinalization> finish(SeparationCommand command, String expectedSession) async {
    final payload = {
      'CodEmpresa': command.company,
      'CodSepararEstoque': command.document,
      'CodCarrinhoPercurso': command.route,
      'CodUsuario': command.user,
      'Operacao': command.operation,
    };
    if (expectedSession.isEmpty || !SeparationFinalization.validCommand(command)) {
      throw DataFailure(message: 'Dados inválidos para finalizar a separação.');
    }
    final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
      baseEvent: 'separacao.finalizar',
      entityJson: payload,
      singleElementList: true,
      expectedSession: expectedSession,
      socket: socket,
      fromJson: (row) => row,
    );
    final result = _parse(rows, command.company, command.document);
    if (result.command != command || session != expectedSession) {
      throw DataFailure(message: 'Confirmação divergente. Consulte a separação.');
    }
    return result;
  }

  @override
  Future<SeparationFinalization?> receipt(int company, int document) async {
    if (!SeparationFinalization.validId(company) || !SeparationFinalization.validId(document)) {
      throw DataFailure(message: 'Identificação inválida da separação.');
    }
    final rows = await SocketRequestHelper.select<Map<String, dynamic>>(
      baseEvent: 'separacao.finalizar.recibo',
      queryBuilder: QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodSepararEstoque', document),
      socket: socket,
      fromJson: (row) => row,
    );
    return rows.isEmpty ? null : _parse(rows, company, document);
  }

  SeparationFinalization _parse(List<Map<String, dynamic>> rows, int company, int document) {
    final result = rows.length == 1 ? SeparationFinalization.parse(rows.single) : null;
    if (result == null || result.command.company != company || result.command.document != document) {
      throw DataFailure(message: 'Recibo inválido da finalização da separação.');
    }
    return result;
  }
}
