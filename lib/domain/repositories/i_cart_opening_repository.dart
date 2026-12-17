abstract interface class ICartOpeningRepository {
  Future<String> open({
    required int company,
    required int document,
    required int cart,
    required int route,
    required int user,
    required Future<bool> Function() validateAccess,
  });
}
