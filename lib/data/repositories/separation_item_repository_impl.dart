import 'package:data7_expedicao/domain/repositories/i_reviewed_scan_repository.dart';
import 'package:data7_expedicao/data/datasources/pending_scans.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_item_situation_model.dart';
import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separation_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

/// Repositorio de SeparationItemModel.
///
/// Refatorado para usar [SocketRequestHelper] (ver doc do helper).
/// Preserva os timeouts originais (`shortNetworkTimeout` no select,
/// `networkTimeout` nas mutations) para manter comportamento existente.
class SeparationItemRepositoryImpl implements BasicRepository<SeparationItemModel>, IReviewedScanRepository {
  SeparationItemRepositoryImpl({this.scans});
  final PendingScans? scans;
  static const String _selectEvent = 'separacao.item.select';
  static const String _deleteEvent = 'separacao.item.delete';

  @override
  Future<List<SeparationItemModel>> select(QueryBuilder queryBuilder) {
    return SocketRequestHelper.select<SeparationItemModel>(
      baseEvent: _selectEvent,
      queryBuilder: queryBuilder,
      fromJson: SeparationItemModel.fromJson,
      timeout: UIConstants.shortNetworkTimeout,
    );
  }

  @override
  Future<List<SeparationItemModel>> insert(SeparationItemModel entity) {
    _requireScan(entity);
    final pending = scans;
    if (pending == null) throw DataError(message: 'Bipagem sem armazenamento de pendências.');
    return pending.insert(entity);
  }

  @override
  Future<ReviewedScan> insertReviewed(SeparationItemModel scan, String demandItem) {
    _requireScan(scan);
    final pending = scans;
    if (pending == null) throw DataError(message: 'Bipagem sem armazenamento de pendências.');
    return pending.insertReviewed(scan, demandItem: demandItem);
  }

  @override
  Future<List<SeparationItemModel>> update(SeparationItemModel entity) async {
    throw DataError(message: 'Use os comandos transacionais de salvamento ou cancelamento do carrinho.');
  }

  void _requireScan(SeparationItemModel entity) {
    if (entity.situacao != ExpeditionItemSituation.separado) {
      throw DataError(message: 'A operação individual exige uma leitura SP.');
    }
  }

  @override
  Future<List<SeparationItemModel>> delete(SeparationItemModel entity) {
    _requireScan(entity);
    return SocketRequestHelper.mutation<SeparationItemModel>(
      baseEvent: _deleteEvent,
      entityJson: entity.toJson(),
      fromJson: SeparationItemModel.fromJson,
      timeout: UIConstants.networkTimeout,
    );
  }
}
