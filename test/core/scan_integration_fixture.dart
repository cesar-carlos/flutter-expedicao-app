import 'dart:io';
import 'package:data7_expedicao/data/datasources/recovery_inbox.dart';

import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/data/datasources/pending_scans.dart';
import 'package:data7_expedicao/data/repositories/expedition_cart_route_internship_consultation_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/scan_review.dart';
import 'package:data7_expedicao/data/repositories/separate_item_repository_impl.dart';
import 'package:data7_expedicao/data/repositories/separation_item_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

SeparationItemRepositoryImpl scanFixture() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('exp-scan-fixture-');
    Hive.init(temp.path);
  });
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });
  final review = ScanReview(
    ExpeditionCartRouteInternshipConsultationRepositoryImpl(),
    SeparateItemRepositoryImpl(),
    SeparationItemRepositoryImpl(),
  );
  return SeparationItemRepositoryImpl(
    scans: PendingScans(
      () async => (
        server: SocketConfig.socketUrl,
        company: 1,
        user: 1,
        login: 1,
        session: SocketConfig.sessionId!,
        generation: 1,
      ),
      (row) => review.stage(row),
      (row, item) => review.review({...row, 'CodSetorEstoqueUsuario': const int.fromEnvironment('TEST_SECTOR')}, item),
      // O teste de repositório não monta telas. A revisão acima consulta o saldo no servidor.
      confirmRecovery: (_, _, _) async {},
      inbox: RecoveryInbox(),
      isCurrent: (scope) =>
          SocketConfig.isConnected && SocketConfig.sessionId == scope.session && SocketConfig.socketUrl == scope.server,
    ),
  );
}
