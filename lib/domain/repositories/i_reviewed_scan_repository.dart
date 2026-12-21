import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';

typedef ReviewedScan = ({SeparationItemModel scan, SeparateItemModel balance});

abstract interface class IReviewedScanRepository {
  Future<ReviewedScan> insertReviewed(SeparationItemModel scan, String demandItem);
}
