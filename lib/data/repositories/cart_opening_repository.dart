import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_opening_repository.dart';

class CartOpeningRepository implements ICartOpeningRepository {
  final dynamic socket;
  CartOpeningRepository({this.socket});

  @override
  Future<String> open({
    required int company,
    required int document,
    required int cart,
    required int route,
    required int user,
    required Future<bool> Function() validateAccess,
  }) async {
    final identity = {'CodEmpresa': company, 'CodCarrinho': cart};
    final key = {...identity, 'CodSepararEstoque': document, 'CodCarrinhoPercurso': route};
    if (user <= 0 || key.values.any((value) => value <= 0)) {
      throw DataFailure(message: 'Códigos inválidos para abrir o carrinho.');
    }
    final session = socket == null ? SocketConfig.sessionId : socket.id as String?;
    if (session == null || session.isEmpty) {
      throw DataFailure(message: 'Sem conexão. Confira a separação antes de continuar.');
    }
    final context = await SocketRequestHelper.select<Map<String, dynamic>>(
      baseEvent: 'separacao.carrinho.contexto',
      queryBuilder: QueryBuilder()
        ..equals('CodEmpresa', company)
        ..equals('CodCarrinho', cart),
      fromJson: (row) => row,
      socket: socket,
    );
    final version = context.length == 1 ? context.single['VersaoCarrinho'] : null;
    if (version is! String || !RegExp(r'^[0-9A-F]{64}$').hasMatch(version) || !_matches(context.single, identity, 1)) {
      throw DataFailure(message: 'Contexto do carrinho inválido. Recarregue a separação.');
    }
    if (!await validateAccess()) {
      throw DataFailure(code: '50090', message: 'O operador ou o vínculo do setor mudou.');
    }
    final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
      baseEvent: 'separacao.carrinho.abrir',
      expectedSession: session,
      singleElementList: true,
      entityJson: {...key, 'CodUsuario': user, 'VersaoCarrinho': version},
      fromJson: (row) => row,
      socket: socket,
    );
    final item = rows.length == 1 ? rows.single['ItemCarrinhoPercurso'] : null;
    if (item is! String ||
        item == '00000' ||
        !RegExp(r'^\d{5}$').hasMatch(item) ||
        !_matches(rows.single, key, 2) ||
        rows.single['Situacao'] != 'SEPARANDO') {
      throw DataFailure(message: 'Recibo de abertura inválido. Confira o percurso.');
    }
    return item;
  }

  bool _matches(Map<String, dynamic> row, Map<String, int> key, int extra) =>
      row.length == key.length + extra && key.entries.every((e) => row[e.key] is int && row[e.key] == e.value);
}
