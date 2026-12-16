import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/i_cart_stage.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/services/cart_stage_history.dart';

typedef EditKey = ({int company, int document, int route, int cart, String item});
typedef ReadCartVersion = Future<String> Function(EditKey key);
typedef CheckReopening = Future<bool> Function(EditKey key, int user, String version);

EditKey editKey(ICartStage stage) => (
  company: stage.codEmpresa,
  document: stage.codOrigem,
  route: stage.codCarrinhoPercurso,
  cart: stage.codCarrinho,
  item: stage.item,
);

class CartEditGuard {
  final BasicConsultationRepository<ExpeditionCartRouteInternshipConsultationModel> stages;
  final ReadCartVersion version;
  CartEditGuard(this.stages, this.version);

  Future<ExpeditionCartRouteInternshipConsultationModel> refresh(ICartStage cart) async {
    final key = editKey(cart);
    final history = await CartStageHistory.recover(
      company: key.company,
      cart: key.cart,
      load: stages.selectConsultation,
      matches: (s) => editKey(s) == key && s.origem.code == 'SE' && s.codUsuarioInicio == cart.codUsuarioInicio,
    );
    if (history == null) throw DataFailure(code: '50092', message: 'Histórico divergente. Confira o carrinho.');
    final stage = history.original;
    if (stage.situacao.code == 'SEPARANDO') await version(key);
    return stage;
  }
}
