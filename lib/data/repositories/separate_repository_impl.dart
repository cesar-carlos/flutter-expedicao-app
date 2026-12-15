import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/data/repositories/separation_finalization_guard.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';

class SeparateRepositoryImpl implements BasicRepository<SeparateModel> {
  static const String _selectEvent = 'separar.select';
  static const String _insertEvent = 'separar.insert';
  static const String _updateEvent = 'separar.update';
  static const String _deleteEvent = 'separar.delete';

  @override
  Future<List<SeparateModel>> select(QueryBuilder queryBuilder) {
    return SocketRequestHelper.select<SeparateModel>(
      baseEvent: _selectEvent,
      queryBuilder: queryBuilder,
      fromJson: SeparateModel.fromJson,
    );
  }

  @override
  Future<List<SeparateModel>> insert(SeparateModel entity) => _write(_insertEvent, entity);

  @override
  Future<List<SeparateModel>> update(SeparateModel entity) => _write(_updateEvent, entity);

  Future<List<SeparateModel>> _write(String event, SeparateModel entity) async {
    rejectDirectSeparationFinalization(entity.situacao.code);
    return SocketRequestHelper.mutation<SeparateModel>(
      baseEvent: event,
      entityJson: entity.toJson(),
      fromJson: SeparateModel.fromJson,
    );
  }

  @override
  Future<List<SeparateModel>> delete(SeparateModel entity) {
    return SocketRequestHelper.mutation<SeparateModel>(
      baseEvent: _deleteEvent,
      entityJson: entity.toJson(),
      fromJson: SeparateModel.fromJson,
    );
  }
}
