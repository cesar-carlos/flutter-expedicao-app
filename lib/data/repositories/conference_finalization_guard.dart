import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_router_situation_model.dart';

void rejectDirectConferenceFinalization(String status) {
  if (status == ExpeditionCartRouterSituation.conferido.code) {
    throw DataError(
      code: 'CONFERENCE_FINALIZATION_REQUIRED',
      message: 'Use o comando conferencia.finalizar para fechar o documento e o percurso da conferência.',
    );
  }
}
