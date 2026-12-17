import 'package:data7_expedicao/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_usecase.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separation_user_sector_consultation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/repositories/i_next_separation_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/get_separation_consultation/get_separation_consultation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/next_separation_user/next_separation_user_usecase.dart';
import 'package:data7_expedicao/presentation/coordinators/next_separation_coordinator.dart';

void main() {
  Future<NextSeparationResult> find({
    String status = 'SEPARANDO',
    int owner = 2,
    String? latestStatus,
    String consistent = 'S',
    bool active = true,
    bool completed = false,
    bool changed = false,
    BuildContext? context,
    _Queue? queue,
    String? Function()? connectionId,
    void Function()? onRead,
  }) {
    const keys = {'CodEmpresa': 1, 'CodSepararEstoque': 100};
    final document = SeparateConsultationModel.fromJson({
      ...keys,
      'Situacao': status,
      'DataEmissao': '2026-12-17',
      'CodUsuariosSeparacao': '2,3',
      'CodSetoresEstoque': '7',
    });
    final link = SeparationUserSectorConsultationModel.fromJson({
      ...keys,
      'CodUsuario': owner,
      'SepararEstoqueSituacao': latestStatus ?? status,
      'SetorConsistente': consistent,
      'CarrinhosAbertosUsuario': 'N',
      'UsuarioConcluiuSetor': completed ? 'S' : 'N',
      'SetorCoberto': completed ? 'S' : 'N',
      'CodSetorEstoque': 7,
    });
    return NextSeparationCoordinator(
      userSessionService: _Session(changed, active),
      nextSeparationUserUseCase: NextSeparationUserUseCase(queue ?? _Queue()),
      getSeparationConsultationUseCase: GetSeparationConsultationUseCase(repository: _Read(document, onRead)),
      checkCompletion: CheckSeparationUserSectorCompletionUseCase(repository: _Read(link)),
    ).findNextSeparation(
      connectionId: connectionId,
      waitUntilReady: context == null ? null : () => DialogRoutes.ready(context),
      canPresent: context == null ? null : () => DialogRoutes.canScan(context),
    );
  }

  test('revoked access after assignment stops navigation without a new mutation', () async {
    final queue = _Queue()..denied = true;
    expect(await find(queue: queue), isA<NextSeparationConsultError>());
    expect(queue.calls, 1);
    expect(queue.validations, 1);
    expect(queue.lastDocument, 100);
  });

  for (final mode in ['reconnected', 'unstable', 'offline']) {
    test('revalidates both reads without a second assignment when $mode', () async {
      final queue = _Queue();
      var reads = 0;
      String? id = 'original';
      final outcome = await find(
        queue: queue,
        connectionId: () => id,
        onRead: () {
          reads++;
          id = switch (mode) {
            'offline' => null,
            'unstable' => 'socket-$reads',
            _ => 'new',
          };
        },
      );
      expect(queue.calls, 1);
      expect(reads, mode == 'offline' ? 1 : 2);
      expect(outcome, mode == 'reconnected' ? isA<NextSeparationReady>() : isA<NextSeparationConsultError>());
    });
  }

  test('A → B → A invalidates the old receipt even with the same identity and connection', () async {
    final queue = _Queue();
    final result = await find(queue: queue, connectionId: () => 'same', onRead: () => queue.sessionGeneration += 2);
    expect(result, isA<NextSeparationSessionError>());
    expect(queue.calls, 1);
    expect(await find(queue: queue), isA<NextSeparationReady>());
    expect(queue.calls, 2);
  });

  test('rejects stale documents and inconsistent coverage after assignment', () async {
    for (final status in ['SEPARADO', 'CANCELADA', 'EM PAUSA', '']) {
      expect(await find(latestStatus: status), isA<NextSeparationConsultError>());
    }
    expect(await find(consistent: 'N'), isA<NextSeparationConsultError>());
  });

  test('does not assign with residual user after logout', () async {
    final queue = _Queue();
    expect(await find(active: false, queue: queue), isA<NextSeparationSessionError>());
    expect(queue.calls, 0);
  });

  for (final mode in ['ready', 'changed', 'lost', 'completed']) {
    testWidgets('should wait for consecutive notices without a new assignment when result is $mode', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      final queue = _Queue()..response = Completer<int?>();
      NextSeparationResult? outcome;
      final pending = find(
        context: context,
        queue: queue,
        completed: mode == 'completed',
        changed: mode == 'changed',
      ).then((result) => outcome = result);
      await tester.pump();
      expect(queue.calls, 1);
      final first = DialogHandle();
      final second = DialogHandle();
      unawaited(first.show(context, (_) => const AlertDialog(title: Text('Aviso')), notice: true));
      await tester.pumpAndSettle();
      if (mode == 'lost') {
        queue.response!.completeError(TimeoutException('sem resposta'));
      } else {
        queue.response!.complete(100);
      }
      await tester.pump();
      expect(outcome, isNull);
      unawaited(second.show(context, (_) => const AlertDialog(title: Text('Segundo aviso')), notice: true));
      first.close();
      await tester.pumpAndSettle();
      expect(outcome, isNull);
      second.close();
      await tester.pumpAndSettle();
      await pending;
      expect(outcome, switch (mode) {
        'changed' => isA<NextSeparationSessionError>(),
        'completed' => isA<NextSeparationCompleted>(),
        'lost' => isA<NextSeparationSearchError>(),
        _ => isA<NextSeparationReady>(),
      });
      expect(queue.calls, 1);
    });
  }

  test('should open a confirmed assignment when document and sector match', () async {
    expect(await find(), isA<NextSeparationReady>());
    expect(await find(status: 'AGUARDANDO'), isA<NextSeparationReady>());
  });
  test('should block navigation when the assignment changes during reload', () async {
    expect(await find(status: 'SEPARADO'), isA<NextSeparationConsultError>());
    expect(await find(owner: 3), isA<NextSeparationConsultError>());
    expect(await find(changed: true), isA<NextSeparationSessionError>());
  });
}

class _Read<T> implements BasicConsultationRepository<T> {
  final T row;
  final void Function()? onRead;
  _Read(this.row, [this.onRead]);
  @override
  Future<List<T>> selectConsultation(QueryBuilder queryBuilder) async {
    onRead?.call();
    return [row];
  }
}

class _Queue implements INextSeparationRepository {
  @override
  int sessionGeneration = 1;
  Completer<int?>? response;
  int calls = 0;
  bool denied = false;
  int validations = 0;
  int? lastDocument;
  @override
  Future<void> revalidate({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
    required int document,
  }) async {
    lastDocument = document;
    validations++;
    if (denied || !await validateAccess()) throw StateError('revoked');
  }

  @override
  Future<int?> assign({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
  }) async {
    calls++;
    return response == null ? 100 : await response!.future;
  }
}

class _Session extends Fake implements IUserSessionService {
  final bool changed;
  final bool active;
  _Session(this.changed, this.active);
  @override
  Future<bool> hasActiveSession() async => active;
  int reads = 0;
  @override
  Future<AppUser?> loadUserSession() async => AppUser.fromJson({
    'CodLoginApp': 1,
    'CodUsuario': 2,
    'Ativo': 'S',
    'UserSystem': {'Ativo': 'S', 'CodEmpresa': 1, 'CodSetorEstoque': 7, 'CodUsuario': changed && reads++ > 0 ? 3 : 2},
  });
}
