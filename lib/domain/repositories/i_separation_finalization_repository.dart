import 'package:data7_expedicao/domain/models/separation_finalization.dart';

abstract interface class ISeparationFinalizationRepository {
  String? get session;
  Future<SeparationFinalization> finish(SeparationCommand command, String expectedSession);
  Future<SeparationFinalization?> receipt(int company, int document);
}
