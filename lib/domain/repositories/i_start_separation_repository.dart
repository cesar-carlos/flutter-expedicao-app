abstract interface class IStartSeparationRepository {
  Future<int> start({
    required int company,
    required int document,
    required int user,
    required int sector,
    required Future<bool> Function() validateAccess,
  });
}
