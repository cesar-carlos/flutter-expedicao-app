import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/repositories/i_next_separation_repository.dart';

class NextSeparationRepositoryImpl implements INextSeparationRepository {
  static bool _validCode(Object? value) => value is int && value > 0 && value <= 2147483647;

  final dynamic socket;
  const NextSeparationRepositoryImpl({this.socket});

  @override
  int get sessionGeneration => QueueOperator.generation;

  @override
  Future<int?> assign({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
  }) async {
    if (!_validCode(company) ||
        !_validCode(user) ||
        !_validCode(sector) ||
        station.trim().isEmpty ||
        station.length > 30 ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(station)) {
      throw ArgumentError('Identificação da estação ou do separador inválida.');
    }
    if (!QueueOperator.available(login)) {
      throw DataError(message: 'Saia e entre novamente no coletor para consultar a fila.');
    }
    final command = {'CodEmpresa': company, 'CodUsuario': user, 'CodSetorEstoque': sector, 'EstacaoSeparacao': station};
    final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
      baseEvent: 'separar.usuario.setor.proxima',
      socket: socket,
      validateAccess: validateAccess,
      singleElementList: true,
      entityJson: command,
      operatorProof: QueueOperator.signer(login, command),
      fromJson: (row) => row,
    );
    if (rows.length != 1) throw const FormatException('Recibo da fila ausente ou duplicado.');
    final row = rows.single;
    if (row.length != 5 ||
        !row.containsKey('CodSepararEstoque') ||
        row['CodEmpresa'] is! int ||
        row['CodEmpresa'] != company ||
        row['CodUsuario'] is! int ||
        row['CodUsuario'] != user ||
        row['CodSetorEstoque'] is! int ||
        row['CodSetorEstoque'] != sector) {
      throw const FormatException('Identificação divergente no recibo da fila.');
    }
    final document = row['CodSepararEstoque'];
    final result = row['Resultado'];
    if (result == 'VAZIA' && document == null) return null;
    if ((result == 'NOVA' || result == 'RETOMADA') && document is int && _validCode(document)) return document;
    throw const FormatException('Resultado da fila incompatível com a separação.');
  }
}
