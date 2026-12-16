import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/cart_edit_guard.dart';

class CartEditionRepository {
  final Object? socket;
  const CartEditionRepository({this.socket});
  static final _format = RegExp(r'^[0-9A-F]{64}$');

  Future<Map<String, dynamic>> _read(EditKey key, {int? user, String? previous, bool recovery = false}) async {
    final fields = <String, Object>{
      'CodEmpresa': key.company,
      'CodSepararEstoque': key.document,
      'CodCarrinhoPercurso': key.route,
      'CodCarrinho': key.cart,
      'ItemCarrinhoPercurso': key.item,
      'CodUsuario': ?user,
      'VersaoAnterior': ?previous,
      if (recovery) 'Recuperacao': 'S',
    };
    final query = QueryBuilder();
    fields.forEach(query.equals);
    final rows = await SocketRequestHelper.select<Map<String, dynamic>>(
      baseEvent: 'separacao.carrinho.edicao',
      queryBuilder: query,
      fromJson: (row) => row,
      socket: socket,
    );
    if (rows.length != 1 ||
        rows.single.length != fields.length + 1 ||
        fields.entries.any((e) => rows.single[e.key] != e.value || (e.value is int && rows.single[e.key] is! int))) {
      throw DataFailure(code: '50092', message: 'Contexto de edição divergente. Recarregue o carrinho.');
    }
    return rows.single;
  }

  Future<String> version(EditKey key) => _version(key, recovery: false);

  Future<String> recoveryVersion(EditKey key) => _version(key, recovery: true);

  Future<String> _version(EditKey key, {required bool recovery}) async {
    final value = (await _read(key, recovery: recovery))['VersaoEdicao'];
    if (value is String && _format.hasMatch(value)) return value;
    throw DataFailure(code: '50092', message: 'Versão de edição inválida. Confira o carrinho.');
  }

  Future<bool> reopened(EditKey key, int user, String previous) async {
    if (user > 0 && _format.hasMatch(previous)) {
      final result = (await _read(key, user: user, previous: previous))['Reaberto'];
      if (result is bool) return result;
    }
    throw DataFailure(code: '50092', message: 'Prova de reabertura inválida. Releia o carrinho.');
  }
}
