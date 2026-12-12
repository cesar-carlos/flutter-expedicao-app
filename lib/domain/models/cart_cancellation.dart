import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';

typedef VerifiedShortage = ({SeparationItemModel row, String version, StockShortageQuantity total});

class CartCancellation {
  final ExpeditionCartRouteInternshipConsultationModel stage;
  final int operatorId;
  final List<VerifiedShortage> marks;
  final bool individual;
  CartCancellation(this.stage, this.operatorId, Iterable<VerifiedShortage> marks, {required this.individual})
    : marks = List.unmodifiable(marks);
}
