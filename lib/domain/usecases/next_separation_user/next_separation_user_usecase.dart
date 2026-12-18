import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/utils/device_helper.dart';
import 'package:data7_expedicao/domain/repositories/i_next_separation_repository.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_failure.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_params.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_success.dart';

class NextSeparationUserUseCase {
  final INextSeparationRepository _repository;
  int? _pendingGeneration;
  int get sessionGeneration => _repository.sessionGeneration;

  NextSeparationUserUseCase(this._repository);

  Future<void> revalidate(NextSeparationUserParams params, int document, Future<bool> Function() validateAccess) {
    final station = DeviceHelper.getDeviceIdentifier().trim();
    return _repository.revalidate(
      login: params.codLoginApp,
      company: params.codEmpresa,
      user: params.codUsuario,
      sector: params.codSetorEstoque!,
      document: document,
      station: station.length > 30 ? station.substring(0, 30) : station,
      validateAccess: validateAccess,
    );
  }

  Future<Result<NextSeparationUserSuccess>> call(
    NextSeparationUserParams params, {
    required Future<bool> Function() validateAccess,
  }) async {
    if (!params.hasValidSector) return Failure(NextSeparationUserFailure.userWithoutSector());
    final user = params.userSystemModel;
    if (!params.isValid ||
        user == null ||
        user.codEmpresa != params.codEmpresa ||
        user.codUsuario != params.codUsuario ||
        user.codSetorEstoque != params.codSetorEstoque) {
      return Failure(NextSeparationUserFailure.invalidParams('Identificação do separador inválida.'));
    }
    final generation = sessionGeneration;
    if (_pendingGeneration == generation) {
      return Failure(NextSeparationUserFailure.assignmentFailed('Aguarde a consulta em andamento.'));
    }
    _pendingGeneration = generation;
    try {
      final station = DeviceHelper.getDeviceIdentifier().trim();
      final document = await _repository.assign(
        validateAccess: validateAccess,
        login: params.codLoginApp,
        company: params.codEmpresa,
        user: params.codUsuario,
        sector: user.codSetorEstoque!,
        station: station.length > 30 ? station.substring(0, 30) : station,
      );
      if (generation != sessionGeneration) {
        return Failure(NextSeparationUserFailure.assignmentFailed('O operador mudou durante a consulta.'));
      }
      return Success(NextSeparationUserSuccess(document));
    } on DataError catch (error) {
      return Failure(AppFailure.fromCaught(error));
    } catch (error) {
      return Failure(UnknownFailure.fromException(error));
    } finally {
      if (_pendingGeneration == generation) _pendingGeneration = null;
    }
  }
}
