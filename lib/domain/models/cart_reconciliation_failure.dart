import 'package:data7_expedicao/core/results/app_failure.dart';

/// O comando pode ter sido confirmado mesmo sem uma leitura confiável do documento.
class CartReconciliationFailure extends DataFailure {
  final bool cartConfirmed;

  CartReconciliationFailure({
    required this.cartConfirmed,
    required String outcome,
    required String code,
    super.exception,
  }) : super(
         code: code,
         message: '$outcome A situação da separação não foi confirmada. Não repita a operação. Recarregue a separação.',
       );
}
