import 'package:data7_expedicao/domain/models/cart_cancellation.dart';

abstract interface class ICartCancellationRepository {
  Future<void> cancelCart(CartCancellation request);
  Future<void> deleteMark(VerifiedShortage mark, void Function() beforeEmit);
}
