import 'package:data7_expedicao/data/repositories/cart_operation.dart';
import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/data/repositories/cart_reconciliation.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/i_cart_save_repository.dart';

class CartSaveRepository implements ICartSaveRepository {
  final Object? socket;
  const CartSaveRepository({this.socket, this.pending, required this.afterCart});
  final PendingCartStore? pending;
  final CartReconciliation afterCart;

  @override
  Future<void> save(
    ExpeditionCartRouteInternshipModel stage,
    int operatorId,
    List<SeparationItemConsultationModel> items, {
    String? version,
  }) async {
    final operation = newCartOperation(version, persistent: pending != null);
    final key = {
      'CodEmpresa': stage.codEmpresa,
      'CodSepararEstoque': stage.codOrigem,
      'CodCarrinho': stage.codCarrinho,
      'CodCarrinhoPercurso': stage.codCarrinhoPercurso,
      'ItemCarrinhoPercurso': stage.item,
    };
    final identity = {...key, 'CodUsuario': operatorId, 'Operacao': ?operation};
    final receipt = operation == null ? key : identity;
    final expected = {...receipt, 'Situacao': 'SEPARADO'};
    await reconcileCartMutation(
      store: pending,
      snapshot: {
        ...identity,
        'CodUsuarioInicio': stage.codUsuarioInicio,
        'VersaoEdicao': ?version,
        'cancel': false,
        'items': [for (final item in items) cartScanSnapshot(item.toJson())],
      },
      confirmedMessage: 'Carrinho salvo.',
      pendingCode: 'SAVE_UNCONFIRMED',
      verify: () => afterCart(stage.codEmpresa, stage.codOrigem, stage.codCarrinhoPercurso),
      send: (session, beforeEmit) async {
        final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
          baseEvent: 'separacao.carrinho.salvar',
          expectedSession: session,
          beforeEmit: beforeEmit,
          singleElementList: true,
          entityJson: {
            ...identity,
            'VersaoEdicao': ?version,
            'Itens': [
              for (final row in items)
                {
                  'Item': row.item,
                  'CodProduto': row.codProduto,
                  'Situacao': row.situacao.code,
                  'Quantidade': row.exactQuantity.wireValue,
                },
            ],
          },
          fromJson: (row) => row,
          socket: socket,
        );
        if (rows.length != 1 || !matchesCartReceipt(rows.single, expected)) {
          throw DataFailure(message: 'Recibo de salvamento inválido. Confira o estado do carrinho.');
        }
      },
    );
  }
}
