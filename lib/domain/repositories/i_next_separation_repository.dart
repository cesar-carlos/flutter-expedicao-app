abstract interface class INextSeparationRepository {
  /// Retorna o documento atribuído ou null exclusivamente para fila vazia.
  Future<int?> assign({
    required int login,
    required int company,
    required int user,
    required int sector,
    required String station,
    required Future<bool> Function() validateAccess,
  });
}
