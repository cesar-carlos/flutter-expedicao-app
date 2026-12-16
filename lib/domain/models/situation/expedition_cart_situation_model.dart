enum ExpeditionCartSituation {
  cancelada('CANCELADA', 'Cancelada'),
  liberado('LIBERADO', 'Liberado'),
  emSeparacao('EM SEPARACAO', 'Em Separação'),
  separadoParcial('SEPARADO PARCIAL', 'Separado parcial'),
  pendenciaEstoque('PENDENCIA ESTOQUE', 'Pendência de estoque'),
  separado('SEPARADO', 'Separado'),
  emConferencia('EM CONFERENCIA', 'Em Conferência'),
  emAndamento('EM ANDAMENTO', 'Em andamento'),
  conferindo('CONFERIDO', 'Conferido'),
  emEmbalagem('EM EMBALAGEM', 'Em embalagem'),
  embalando('EMBALANDO', 'Embalando'),
  embalado('EMBALADO', 'Embalado'),
  emEntrega('EM ENTREGA', 'Em Entrega'),
  entregue('ENTREGUE', 'Entregue'),
  finalizada('FINALIZADA', 'Finalizada'),
  emPausa('EM PAUSA', 'Em Pausa'),
  vazio('', '');

  const ExpeditionCartSituation(this.code, this.description);

  final String code;
  final String description;
  static ExpeditionCartSituation? fromCode(String code) {
    try {
      final normalized = (code.trim()).toUpperCase();
      return ExpeditionCartSituation.values.firstWhere((situation) => situation.code == normalized);
    } catch (e) {
      return null;
    }
  }

  static List<String> getAllCodes() {
    return ExpeditionCartSituation.values.map((e) => e.code).toList();
  }

  static List<String> getAllDescriptions() {
    return ExpeditionCartSituation.values.map((e) => e.description).toList();
  }

  static bool isValidSituation(String code) {
    return fromCode(code) != null;
  }

  static String getDescription(String code) {
    return fromCode(code)?.description ?? code;
  }

  static Map<String, String> getSituacaoMap() {
    return Map.fromEntries(
      ExpeditionCartSituation.values.map((situation) => MapEntry(situation.code, situation.description)),
    );
  }
}

extension ExpeditionCartSituationExtension on String {
  ExpeditionCartSituation? get asCartSituation => ExpeditionCartSituation.fromCode(this);
  String get cartSituationDescription => ExpeditionCartSituation.getDescription(this);
}

class ExpeditionCartSituationModel {
  ExpeditionCartSituationModel._();

  static String getDescription(String code) => ExpeditionCartSituation.getDescription(code);

  static bool isValidSituation(String code) => ExpeditionCartSituation.isValidSituation(code);

  static List<String> getAllCodes() => ExpeditionCartSituation.getAllCodes();

  static List<String> getAllDescriptions() => ExpeditionCartSituation.getAllDescriptions();

  static Map<String, String> get situacao => ExpeditionCartSituation.getSituacaoMap();
}
