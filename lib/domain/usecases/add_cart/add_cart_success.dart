import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_consultation_model.dart';

class AddCartSuccess {
  final ExpeditionCartConsultationModel addedCart;
  final int? codCarrinhoPercurso;
  final ExpeditionCartRouteInternshipModel? stage;
  final String message;

  const AddCartSuccess({required this.addedCart, required this.message, this.codCarrinhoPercurso, this.stage});

  @override
  String toString() => 'AddCartSuccess(message: $message, codCarrinho: ${addedCart.codCarrinho})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AddCartSuccess && other.addedCart.codCarrinho == addedCart.codCarrinho && other.message == message;
  }

  @override
  int get hashCode => addedCart.codCarrinho.hashCode ^ message.hashCode;
}
