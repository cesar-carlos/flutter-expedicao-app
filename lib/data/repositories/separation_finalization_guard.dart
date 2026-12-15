import 'package:data7_expedicao/core/errors/app_error.dart';
import 'package:data7_expedicao/domain/models/separation_finalization.dart';

void rejectDirectSeparationFinalization(String status) {
  if (SeparationFinalization.statuses.contains(status)) {
    throw DataError(
      code: 'SEPARATION_FINALIZATION_REQUIRED',
      message: 'Use o comando separacao.finalizar para fechar o documento e o percurso da separação.',
    );
  }
}
