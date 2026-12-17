import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_user_sector_consultation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_next_separation_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_link/check_separation_user_sector_link_usecase.dart';
import 'package:data7_expedicao/domain/usecases/get_separation_consultation/get_separation_consultation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_usecase.dart';
import 'package:data7_expedicao/domain/usecases/resolve_separation_user_link/resolve_separation_user_link_usecase.dart';
import 'package:data7_expedicao/presentation/coordinators/next_separation_coordinator.dart';

void main() {
  Future<NextSeparationResult> find({String status = 'SEPARANDO', int owner = 2, bool changed = false}) {
    const keys = {'CodEmpresa': 1, 'CodSepararEstoque': 100};
    final document = SeparateConsultationModel.fromJson({
      ...keys,
      'Situacao': status,
      'DataEmissao': '2026-12-17',
      'CodUsuariosSeparacao': '2,3',
      'CodSetoresEstoque': '7',
    });
    final link = SeparationUserSectorConsultationModel.fromJson({...keys, 'CodUsuario': owner, 'CodSetorEstoque': 7});
    return NextSeparationCoordinator(
      userSessionService: _Session(changed),
      nextSeparationUserUseCase: NextSeparationUserUseCase(_Queue()),
      getSeparationConsultationUseCase: GetSeparationConsultationUseCase(repository: _Read(document)),
      resolveLink: ResolveSeparationUserLinkUseCase(
        checkLinkUseCase: CheckSeparationUserSectorLinkUseCase(repository: _Read(link)),
      ),
    ).findNextSeparation();
  }

  test('should open a confirmed assignment when document and sector match', () async {
    expect(await find(), isA<NextSeparationReady>());
    expect(await find(status: 'AGUARDANDO'), isA<NextSeparationReady>());
  });
  test('should block navigation when the assignment changes during reload', () async {
    expect(await find(status: 'SEPARADO'), isA<NextSeparationConsultError>());
    expect(await find(owner: 3), isA<NextSeparationAssignmentError>());
    expect(await find(changed: true), isA<NextSeparationSessionError>());
  });
}

class _Read<T> implements BasicConsultationRepository<T> {
  final T row;
  _Read(this.row);
  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async => [row];
}

class _Queue implements INextSeparationRepository {
  @override
  Future<int?> assign({required int company, required int user, required int sector, required String station}) async =>
      100;
}

class _Session extends Fake implements IUserSessionService {
  final bool changed;
  _Session(this.changed);
  int reads = 0;
  @override
  Future<AppUser?> loadUserSession() async => AppUser.fromJson({
    'CodLoginApp': 1,
    'Ativo': 'S',
    'UserSystem': {'Ativo': 'S', 'CodEmpresa': 1, 'CodSetorEstoque': 7, 'CodUsuario': changed && reads++ > 0 ? 3 : 2},
  });
}
