import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

/// A linha do pedido é somente leitura. O servidor calcula o saldo a partir das bipagens.
class SeparateItemRepositoryImpl implements BasicRepository<SeparateItemModel> {
  static const String _selectEvent = 'separar.item.select';

  @override
  Future<List<SeparateItemModel>> select(QueryBuilder queryBuilder) {
    return SocketRequestHelper.select<SeparateItemModel>(
      baseEvent: _selectEvent,
      queryBuilder: queryBuilder,
      fromJson: SeparateItemModel.fromJson,
    );
  }

  Future<List<SeparateItemModel>> _readOnly() async {
    throw DataError(
      code: 'READ_ONLY',
      message:
          'A linha do pedido é somente leitura. Registre ou exclua a bipagem para o servidor recalcular QuantidadeSeparacao.',
    );
  }

  @override
  Future<List<SeparateItemModel>> insert(SeparateItemModel entity) => _readOnly();

  @override
  Future<List<SeparateItemModel>> update(SeparateItemModel entity) => _readOnly();

  @override
  Future<List<SeparateItemModel>> delete(SeparateItemModel entity) => _readOnly();
}
