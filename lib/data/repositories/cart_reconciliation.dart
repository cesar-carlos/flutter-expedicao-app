import 'package:data7_expedicao/data/datasources/pending_cart_store.dart';
import 'package:data7_expedicao/domain/models/cart_reconciliation_failure.dart';
import 'package:data7_expedicao/core/results/index.dart';

typedef CartReconciliation = Future<bool> Function(int company, int document, int route);

/// A confirmação do carrinho e a validação do documento são independentes.
Future<void> reconcileCartMutation({
  required Future<void> Function(String? session, void Function()? beforeEmit) send,
  required Future<bool> Function() verify,
  required String confirmedMessage,
  required String pendingCode,
  required PendingCartStore? store,
  required Map<String, dynamic> snapshot,
}) async {
  bool verified = false;
  Future<bool> valid() async => store == null ? await verify() : verified;
  try {
    if (store == null) {
      await send(null, null);
    } else {
      await store.run(snapshot, send, (result) {
        verified = result;
      });
    }
  } catch (error) {
    // Uma releitura válida também pode corresponder ao fechamento de outra sessão.
    if (await valid() && !snapshot.containsKey('Operacao')) rethrow;
    final cause = AppFailure.fromCaught(error);
    if (cause.code == 'CART_PENDING') rethrow;
    final conflict = const {'50090', '50091', '50092', 'INVALID_PAYLOAD', 'NOT_FOUND'}.contains(cause.code);
    throw CartReconciliationFailure(
      cartConfirmed: false,
      code: conflict ? cause.code! : pendingCode,
      outcome: conflict ? '[${cause.code}] Confira o carrinho.' : 'Operação do carrinho sem confirmação.',
      exception: error,
    );
  }
  if (!await valid()) {
    throw CartReconciliationFailure(cartConfirmed: true, code: pendingCode, outcome: confirmedMessage);
  }
}

Map<String, dynamic> cartScanSnapshot(Map<String, dynamic> row) => {
  for (final field in const [
    'Item',
    'Situacao',
    'CodProduto',
    'CodUnidadeMedida',
    'Quantidade',
    'CodSeparador',
    'SessionId',
  ])
    field: row[field],
};
