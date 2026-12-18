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
  Future<void> revalidate({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
    required int document,
  }) async {
    if (!_validCode(document)) throw ArgumentError.value(document);
    await _request(login, company, user, sector, station, validateAccess, document);
  }

  @override
  Future<int?> assign({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
  }) => _request(login, company, user, sector, station, validateAccess, null);

  Future<int?> _request(
    int login,
    int company,
    int user,
    int sector,
    String station,
    Future<bool> Function() validateAccess,
    int? expected,
  ) async {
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
    final command = {
      'CodEmpresa': company,
      'CodUsuario': user,
      'CodSetorEstoque': sector,
      'EstacaoSeparacao': station,
      'CodSepararEstoque': ?expected,
    };
    final generation = sessionGeneration;
    final List<Map<String, dynamic>> rows;
    try {
      rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
        baseEvent: expected == null ? 'separar.usuario.setor.proxima' : 'separar.usuario.setor.proxima.revalidar',
        socket: socket,
        validateAccess: validateAccess,
        singleElementList: true,
        entityJson: command,
        operatorProof: QueueOperator.signer(login, command),
        fromJson: (row) => row,
      );
    } on DataError catch (error) {
      if (generation == sessionGeneration && error.message.contains('FILA_SESSAO_INVALIDA')) {
        await QueueOperator.logout();
      }
      rethrow;
    }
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
    if (expected != null && (result != 'RETOMADA' || document != expected)) {
      throw const FormatException('Pendencia da fila alterada.');
    }
    if (result == 'VAZIA' && document == null) return null;
    if ((result == 'NOVA' || result == 'RETOMADA') && document is int && _validCode(document)) return document;
    throw const FormatException('Resultado da fila incompatível com a separação.');
  }
}
