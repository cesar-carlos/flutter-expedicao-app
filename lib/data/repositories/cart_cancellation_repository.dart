import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/cart_reconciliation.dart';
import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_cancellation_repository.dart';

class CartCancellationRepository implements ICartCancellationRepository {
  final dynamic socket;
  CartCancellationRepository({this.socket, this.pending, required this.afterCart});
  final PendingCartStore? pending;
  final CartReconciliation afterCart;

  @override
  Future<void> cancelCart(CartCancellation request) async {
    final stage = request.stage;
    final key = {
      'CodEmpresa': stage.codEmpresa,
      'CodSepararEstoque': stage.codOrigem,
      'CodCarrinho': stage.codCarrinho,
      'CodCarrinhoPercurso': stage.codCarrinhoPercurso,
      'ItemCarrinhoPercurso': stage.item,
    };
    await reconcileCartMutation(
      store: pending,
      snapshot: {
        ...key,
        'CodUsuarioInicio': stage.codUsuarioInicio,
        'CodUsuario': request.operatorId,
        'VersaoEdicao': ?request.version,
        'cancel': true,
        'items': [
          for (final item in request.physicalScans) cartScanSnapshot(item.toJson()),
          for (final mark in request.marks) cartScanSnapshot(mark.row.toJson()),
        ],
      },
      confirmedMessage: 'Carrinho cancelado.',
      pendingCode: 'CANCEL_UNCONFIRMED',
      verify: () => afterCart(stage.codEmpresa, stage.codOrigem, stage.codCarrinhoPercurso),
      send: (session, beforeEmit) async {
        await _send(
          'separacao.carrinho.cancelar',
          {
            ...key,
            'CodUsuario': request.operatorId,
            'VersaoEdicao': ?request.version,
            'Quebras': [
              for (final mark in request.marks)
                {'ItemMarca': mark.row.item, 'CodProduto': mark.row.codProduto, 'VersaoQuebra': mark.version},
            ],
          },
          {...key, 'Situacao': 'CANCELADA'},
          session: session,
          beforeEmit: beforeEmit,
        );
      },
    );
  }

  @override
  Future<void> deleteMark(VerifiedShortage mark) async {
    final row = mark.row;
    await _send(
      'separacao.item.delete',
      {...row.toJson(), 'VersaoQuebra': mark.version},
      {
        'CodEmpresa': row.codEmpresa,
        'CodSepararEstoque': row.codSepararEstoque,
        'Item': row.item,
        'CodProduto': row.codProduto,
        'Situacao': 'QE',
        'CodCarrinhoPercurso': row.codCarrinhoPercurso,
        'ItemCarrinhoPercurso': row.itemCarrinhoPercurso,
        'CodSeparador': row.codSeparador,
        'CodUnidadeMedida': row.codUnidadeMedida,
        'Quantidade': mark.total.wireValue,
      },
    );
  }

  Future<void> _send(
    String event,
    Map<String, dynamic> payload,
    Map<String, dynamic> expected, {
    String? session,
    void Function()? beforeEmit,
  }) async {
    final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
      baseEvent: event,
      expectedSession: session,
      beforeEmit: beforeEmit,
      singleElementList: true,
      entityJson: payload,
      fromJson: (row) => row,
      socket: socket,
    );
    if (rows.length != 1 ||
        expected.entries.any((e) {
          final actual = rows.single[e.key];
          return actual != e.value || (e.value is int && actual is! int);
        })) {
      throw DataFailure(message: 'Recibo de cancelamento inválido. Confira o estado antes de continuar.');
    }
  }
}
