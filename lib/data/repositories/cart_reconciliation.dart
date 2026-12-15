import 'package:data7_expedicao/domain/models/cart_reconciliation_failure.dart';
import 'package:data7_expedicao/core/results/index.dart';

typedef CartReconciliation = Future<bool> Function(int company, int document, int route);

/// A confirmação do carrinho e a validação do documento são independentes.
Future<void> reconcileCartMutation({
  required Future<void> Function() send,
  required Future<bool> Function() verify,
  required String confirmedMessage,
  required String pendingCode,
}) async {
  try {
    await send();
  } catch (error) {
    if (await verify()) rethrow;
    final cause = AppFailure.fromCaught(error);
    final conflict = const {'50090', '50091', '50092', 'INVALID_PAYLOAD', 'NOT_FOUND'}.contains(cause.code);
    throw CartReconciliationFailure(
      cartConfirmed: false,
      code: conflict ? cause.code! : pendingCode,
      outcome: conflict ? '[${cause.code}] Confira o carrinho.' : 'Operação do carrinho sem confirmação.',
      exception: error,
    );
  }
  if (!await verify()) {
    throw CartReconciliationFailure(cartConfirmed: true, code: pendingCode, outcome: confirmedMessage);
  }
}
