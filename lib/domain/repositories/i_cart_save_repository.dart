import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_consultation_model.dart';

abstract interface class ICartSaveRepository {
  Future<void> save(
    ExpeditionCartRouteInternshipModel stage,
    int operatorId,
    List<SeparationItemConsultationModel> items, {
    String? version,
  });
}
