import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separation_user_sector_consultation_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_params.dart';

class CheckSeparationUserSectorCompletionUseCase {
  final BasicConsultationRepository<SeparationUserSectorConsultationModel> _repository;

  CheckSeparationUserSectorCompletionUseCase({
    required BasicConsultationRepository<SeparationUserSectorConsultationModel> repository,
  }) : _repository = repository;

  static const String _fieldCodEmpresa = 'CodEmpresa';
  static const String _fieldCodSepararEstoque = 'CodSepararEstoque';
  static const String _fieldCodSetorEstoque = 'CodSetorEstoque';

  Future<Result<bool>> call(CheckSeparationUserSectorCompletionParams params) async {
    if (!params.isValid) {
      return Failure(ValidationFailure.fromErrors(params.validationErrors));
    }

    final query = QueryBuilder()
      ..equals(_fieldCodEmpresa, params.codEmpresa)
      ..equals(_fieldCodSepararEstoque, params.codSepararEstoque)
      ..equals(_fieldCodSetorEstoque, params.codSetorEstoque);

    try {
      final results = await _repository.selectConsultation(query);
      if (results.length != 1) return Failure(DataFailure.notFound('Vínculo único do setor'));
      final row = results.single;
      if (row.setorConsistente != 'S' ||
          !const {ExpeditionSituation.aguardando, ExpeditionSituation.separando}.contains(row.separarEstoqueSituacao) ||
          !const {'S', 'N'}.contains(row.carrinhosAbertosUsuario) ||
          row.codEmpresa != params.codEmpresa ||
          row.codSepararEstoque != params.codSepararEstoque ||
          row.codSetorEstoque != params.codSetorEstoque ||
          row.codUsuario != params.codUsuario ||
          !const {'S', 'N'}.contains(row.usuarioConcluiuSetor) ||
          !const {'S', 'N'}.contains(row.setorCoberto) ||
          (row.usuarioConcluiuSetor == 'S' &&
              (row.separarEstoqueSituacao != ExpeditionSituation.separando ||
                  row.setorCoberto != 'S' ||
                  row.carrinhosAbertosUsuario == 'S'))) {
        return Failure(ValidationFailure.fromErrors(['Dados de conclusão do setor inconsistentes.']));
      }
      return Success(row.usuarioConcluiuSetor == 'S');
    } on DataError catch (e) {
      return Failure(AppFailure.fromCaught(e));
    } on Exception catch (e) {
      return Failure(UnknownFailure.fromException(e));
    } catch (e) {
      // Bug H: catch generico para `Error`s nao capturados por `on Exception`.
      return Failure(UnknownFailure(message: 'Erro inesperado: $e'));
    }
  }
}
