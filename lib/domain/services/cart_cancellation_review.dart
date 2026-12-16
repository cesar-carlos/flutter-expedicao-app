import 'package:data7_expedicao/domain/models/cart_cancellation.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cancellation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/cancel_cart/cancel_cart_usecase.dart';

// A identidade é a do estágio original. O carrinho físico pode estar em novo uso.
class CartCancellationReview {
  final CancelCartUseCase cancellation;
  final BasicRepository<ExpeditionCancellationModel> audit;
  final BasicRepository<ExpeditionCartModel> carts;
  const CartCancellationReview(this.cancellation, this.audit, this.carts);

  Future<String> check(CartCancellation request, {required bool confirmed}) async {
    final cart = request.stage;
    final (stage, scans, physical, entries) = await (
      cancellation.readStage(cart),
      cancellation.readScans(cart),
      carts.select(
        QueryBuilder()
          ..equals('CodEmpresa', cart.codEmpresa)
          ..equals('CodCarrinho', cart.codCarrinho),
      ),
      audit.select(
        QueryBuilder()
          ..equals('CodEmpresa', cart.codEmpresa)
          ..equals('Origem', 'CP')
          ..equals('CodOrigem', cart.codCarrinhoPercurso)
          ..equals('ItemOrigem', cart.item),
      ),
    ).wait;
    if (physical.length != 1 ||
        physical.single.codEmpresa != cart.codEmpresa ||
        physical.single.codCarrinho != cart.codCarrinho) {
      throw const StockShortageFailure('Não foi possível verificar o carrinho físico.');
    }
    final byItem = {for (final scan in scans) scan.item: scan};
    final validScans =
        byItem.length == scans.length &&
        scans.every(
          (scan) =>
              scan.codEmpresa == cart.codEmpresa &&
              scan.codSepararEstoque == cart.codOrigem &&
              scan.codCarrinhoPercurso == cart.codCarrinhoPercurso &&
              scan.itemCarrinhoPercurso == cart.item,
        );
    final open = stage.situacao == ExpeditionSituation.separando;
    if (physical.single.situacao != (open ? ExpeditionCartSituation.emSeparacao : ExpeditionCartSituation.liberado)) {
      throw const StockShortageFailure('Situação do cadastro incompatível com o cancelamento.');
    }
    if (!validScans ||
        !request.physicalScans.every((original) {
          final current = byItem[original.item];
          return current != null &&
              current.codProduto == original.codProduto &&
              current.codUnidadeMedida == original.codUnidadeMedida &&
              current.codSeparador == original.codSeparador &&
              current.exactQuantity == original.exactQuantity &&
              current.sessionId == original.sessionId &&
              current.situacao == (open ? original.situacao : ExpeditionItemSituation.cancelado);
        })) {
      throw const StockShortageFailure('Leituras físicas divergentes. Solicite revisão antes de continuar.');
    }
    if (!confirmed && stage.situacao == ExpeditionSituation.separando && entries.isEmpty) {
      return 'Estágio aberto sem auditoria. Revise as faltas e confirme novamente.';
    }
    if (stage.situacao != ExpeditionSituation.cancelada ||
        entries.length != 1 ||
        entries.single.codEmpresa != cart.codEmpresa ||
        entries.single.origem.code != 'CP' ||
        entries.single.codOrigem != cart.codCarrinhoPercurso ||
        entries.single.itemOrigem != cart.item ||
        entries.single.codMotivoCancelamento != 1 ||
        entries.single.codUsuarioCancelamento != request.operatorId ||
        stage.codUsuarioFinalizacao != request.operatorId ||
        request.marks.any((mark) => byItem.containsKey(mark.row.item)) ||
        scans.any((r) => r.situacao != ExpeditionItemSituation.cancelado)) {
      throw const StockShortageFailure('Estágio, itens ou auditoria divergentes. Solicite revisão antes de continuar.');
    }
    return 'O cancelamento consta na auditoria. Não repita a operação.';
  }
}
