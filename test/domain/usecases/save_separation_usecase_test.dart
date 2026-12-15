import 'package:data7_expedicao/domain/models/separation_finalization.dart';
import 'package:data7_expedicao/domain/repositories/i_separation_finalization_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/entity_type_model.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_model.dart';
import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/save_separation/save_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation/save_separation_usecase.dart';

void main() {
  group('SaveSeparationUseCase', () {
    test('retorna ValidationFailure quando parametros invalidos', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([]),
        cartRouteRepository: _MemCartRoute([]),
        separateRepository: _MemSeparate([]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 0, codSepararEstoque: 1));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<ValidationFailure>());
    });

    test('retorna DataFailure quando separacao nao existe', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<DataFailure>());
    });

    test('retorna BusinessFailure quando situacao da separacao nao e SEPARANDO', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate(situacao: ExpeditionSituation.separado)]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<BusinessFailure>());
    });

    test('progresso S/N é distinto da situação do documento', () {
      for (final flag in ['S', 'N']) {
        expect(_progress(processoSeparacao: flag).toJson()['ProcessoSeparacao'], flag);
      }
      expect(() => _progress(processoSeparacao: 'SEPARANDO'), throwsFormatException);
    });

    test('pendência do carrinho impede novo F12 do documento', () async {
      final api = _Finish();
      final uc = SaveSeparationUseCase(
        finalizations: api,
        checkPending: (company, document) async => throw DataFailure(message: 'Recarregue', code: 'CART_PENDING'),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate()]),
      );
      final result = await uc(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));
      expect(result.exceptionOrNull(), isA<DataFailure>().having((e) => e.code, 'code', 'CART_PENDING'));
      expect(api.calls, 0);
    });

    test('impede envio com origem divergente no progresso', () async {
      final api = _Finish();
      final uc = SaveSeparationUseCase(
        finalizations: api,
        separateProgressRepository: _MemProgress([_progress(origin: 999)]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate()]),
      );
      expect(
        (await uc(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100))).isError(),
        isTrue,
      );
      expect(api.calls, 0);
    });

    test('retorna BusinessFailure quando ProcessoSeparacao é N', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress(processoSeparacao: 'N')]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate()]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      final err = result.exceptionOrNull();
      expect(err, isA<BusinessFailure>());
      expect((err as BusinessFailure).message, contains('Processo de separação'));
    });

    test('retorna BusinessFailure quando situacao do progresso nao e SEPARANDO', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress(situacao: ExpeditionSituation.separado)]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate()]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<BusinessFailure>());
    });

    test('retorna DataFailure quando progresso nao existe', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _MemSeparate([_separate()]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<DataFailure>());
    });

    test('retorna DataFailure quando carrinho percurso nao existe', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: _MemCartRoute([]),
        separateRepository: _MemSeparate([_separate()]),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<DataFailure>());
    });

    test('consulta de percurso ativo exige EM SEPARACAO', () async {
      final cartRepo = _MemCartRoute([]);
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: cartRepo,
        separateRepository: _MemSeparate([_separate()]),
      );

      await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      final situacaoFilter = cartRepo.lastQuery?.params.where(
        (param) => param.key == 'Situacao' && param.operator == '=',
      );
      expect(situacaoFilter, isNotNull);
      expect(situacaoFilter!.single.value, equals('EM SEPARACAO'));
    });

    for (final mode in ['ok', 'lost', 'missing', 'different', 'partial', 'advanced', 'wrongRoute']) {
      test('comando único e releitura sem CRUD - $mode', () async {
        final routes = _MemCartRoute([_cart()]);
        final docs = _MemSeparate([_separate()]);
        final api = _Finish()
          ..onFinish = (command) {
            final status = mode == 'partial' ? ExpeditionSituation.separadoParcial : ExpeditionSituation.separado;
            docs._rows[0] = _separate(situacao: status);
            routes._rows[0] = _cart().copyWith(
              codCarrinhoPercurso: mode == 'wrongRoute' ? 99 : 200,
              situacao: mode == 'advanced'
                  ? ExpeditionCartSituation.conferindo
                  : ExpeditionCartSituation.fromCode(status.code),
            );
            return SeparationFinalization(command, status.code);
          }
          ..mode = mode;
        final uc = SaveSeparationUseCase(
          finalizations: api,
          separateProgressRepository: _MemProgress([_progress()]),
          cartRouteRepository: routes,
          separateRepository: docs,
        );
        const params = SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100);
        final first = uc(params);
        expect((await uc(params)).isError(), isTrue);
        final result = await first;
        expect(result.isSuccess(), ['ok', 'lost', 'advanced', 'partial'].contains(mode));
        expect(api.calls, 1);
        expect(api.reads, ['lost', 'missing', 'different'].contains(mode) ? 1 : 0);
        expect(routes.lastQuery!.params.last.value, 200);
        expect(routes.writes + docs.writes, 0);
        if (mode == 'different') {
          expect(result.exceptionOrNull(), isA<BusinessFailure>());
          expect((await uc(params)).isError(), isTrue);
          expect(api.calls, 1);
          expect(api.reads, 1);
        }
        if (mode == 'missing') {
          expect((await uc(params)).isError(), isTrue);
          expect(api.calls, 1);
          expect(api.reads, 2);
        }
      });
    }

    test('mapeia DataError da rede para NetworkFailure', () async {
      final uc = SaveSeparationUseCase(
        finalizations: _Finish(),
        separateProgressRepository: _MemProgress([_progress()]),
        cartRouteRepository: _MemCartRoute([_cart()]),
        separateRepository: _ThrowingSeparate(DataError(message: 'socket')),
      );

      final result = await uc.call(const SaveSeparationParams(codUsuario: 7, codEmpresa: 1, codSepararEstoque: 100));

      expect(result.isError(), isTrue);
      expect(result.exceptionOrNull(), isA<NetworkFailure>());
    });
  });
}

SeparateProgressConsultationModel _progress({
  ExpeditionSituation situacao = ExpeditionSituation.separando,
  String processoSeparacao = 'S',
  int origin = 100,
}) {
  return SeparateProgressConsultationModel.fromJson({
    'CodEmpresa': 1,
    'CodSepararEstoque': 100,
    'Origem': 'OB',
    'CodOrigem': origin,
    'Situacao': situacao.code,
    'ProcessoSeparacao': processoSeparacao,
    'QuantidadeItens': 2,
    'QuantidadeItensSeparado': 2,
    'QuantidadeItensFaltaEstoque': 0,
    'QuantidadeItensRestante': 0,
  });
}

SeparateModel _separate({ExpeditionSituation situacao = ExpeditionSituation.separando}) {
  return SeparateModel(
    codEmpresa: 1,
    codSepararEstoque: 100,
    origem: ExpeditionOrigem.orcamentoBalcao,
    codOrigem: 100,
    codTipoOperacaoExpedicao: 1,
    tipoEntidade: EntityType.cliente,
    codEntidade: 1,
    nomeEntidade: 'Cliente',
    situacao: situacao,
    data: DateTime(2026, 1, 1),
    hora: '08:00:00',
    codPrioridade: 1,
  );
}

ExpeditionCartRouteModel _cart() {
  return ExpeditionCartRouteModel(
    codEmpresa: 1,
    codCarrinhoPercurso: 200,
    origem: ExpeditionOrigem.separacaoEstoque,
    codOrigem: 100,
    situacao: ExpeditionCartSituation.emSeparacao,
    dataInicio: DateTime(2026, 1, 1),
    horaInicio: '08:00:00',
  );
}

class _MemProgress implements BasicConsultationRepository<SeparateProgressConsultationModel> {
  _MemProgress(this.rows);

  final List<SeparateProgressConsultationModel> rows;

  @override
  Future<List<SeparateProgressConsultationModel>> selectConsultation(QueryBuilder queryBuilder) async {
    return List<SeparateProgressConsultationModel>.from(rows);
  }
}

class _MemSeparate implements BasicRepository<SeparateModel> {
  _MemSeparate(List<SeparateModel> rows) : _rows = List<SeparateModel>.from(rows);

  final List<SeparateModel> _rows;

  int writes = 0;

  @override
  Future<List<SeparateModel>> delete(SeparateModel entity) async => <SeparateModel>[];

  @override
  Future<List<SeparateModel>> insert(SeparateModel entity) async => <SeparateModel>[];

  @override
  Future<List<SeparateModel>> select(QueryBuilder queryBuilder) async => List<SeparateModel>.from(_rows);

  @override
  Future<List<SeparateModel>> update(SeparateModel entity) async {
    writes++;
    throw StateError("CRUD");
  }
}

class _MemCartRoute implements BasicRepository<ExpeditionCartRouteModel> {
  _MemCartRoute(List<ExpeditionCartRouteModel> rows) : _rows = List<ExpeditionCartRouteModel>.from(rows);

  final List<ExpeditionCartRouteModel> _rows;
  QueryBuilder? lastQuery;

  int writes = 0;

  @override
  Future<List<ExpeditionCartRouteModel>> delete(ExpeditionCartRouteModel entity) async => <ExpeditionCartRouteModel>[];

  @override
  Future<List<ExpeditionCartRouteModel>> insert(ExpeditionCartRouteModel entity) async => <ExpeditionCartRouteModel>[];

  @override
  Future<List<ExpeditionCartRouteModel>> select(QueryBuilder queryBuilder) async {
    lastQuery = queryBuilder;
    return List<ExpeditionCartRouteModel>.from(_rows);
  }

  @override
  Future<List<ExpeditionCartRouteModel>> update(ExpeditionCartRouteModel entity) async {
    writes++;
    throw StateError("CRUD");
  }
}

class _ThrowingSeparate implements BasicRepository<SeparateModel> {
  _ThrowingSeparate(this.error);

  final DataError error;

  @override
  Future<List<SeparateModel>> delete(SeparateModel entity) async => <SeparateModel>[];

  @override
  Future<List<SeparateModel>> insert(SeparateModel entity) async => <SeparateModel>[];

  @override
  Future<List<SeparateModel>> select(QueryBuilder queryBuilder) async => throw error;

  @override
  Future<List<SeparateModel>> update(SeparateModel entity) async => <SeparateModel>[];
}

class _Finish extends Fake implements ISeparationFinalizationRepository {
  @override
  String get session => 'socket';
  int calls = 0, reads = 0;
  String mode = 'ok';
  late SeparationFinalization Function(SeparationCommand) onFinish;
  late SeparationFinalization result;
  @override
  Future<SeparationFinalization> finish(SeparationCommand command, String expectedSession) async {
    calls++;
    result = onFinish(command);
    if (['lost', 'missing', 'different'].contains(mode)) throw DataError(message: 'timeout');
    return result;
  }

  @override
  Future<SeparationFinalization?> receipt(int company, int document) async {
    reads++;
    if (mode == 'missing') return null;
    if (mode == 'different') {
      return SeparationFinalization((
        company: company,
        document: document,
        route: 200,
        user: 7,
        operation: '1b37ae03-588c-4e79-be98-7de14217b8a5',
      ), result.status);
    }
    return result;
  }
}
