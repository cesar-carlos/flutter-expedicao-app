import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';

/// Utilitários para operações de picking
class PickingUtils {
  static int? assignedSector(int? sector) => sector == 0 ? null : sector;

  static bool allowsSector(int? user, int? product) =>
      assignedSector(user) == null || assignedSector(product) == null || user == product;

  // Compilada uma única vez (nível de classe) em vez de a cada comparação
  // de sort. Antes era criada dentro do comparador, recompilando a regex
  // O(n log n) vezes por ordenação.
  static final RegExp _leadingDigitsRegExp = RegExp(r'^(\d+)');

  /// Ordena itens por setor de estoque e depois por endereço usando ordenação natural
  ///
  /// REGRA DE NEGÓCIO:
  /// 1. Produtos SEM setor (setor nulo ou zero) aparecem PRIMEIRO para todos os usuários
  /// 2. Depois, produtos DO setor do usuário logado (se o usuário tiver setor)
  /// 3. Dentro de cada grupo (sem setor / com setor), ordenar por endereço (ordenação natural)
  static List<SeparateItemConsultationModel> sortItemsByAddress(
    List<SeparateItemConsultationModel> items, {
    int? userSectorCode,
  }) {
    return List.from(items)..sort((a, b) {
      final sectorA = assignedSector(a.codSetorEstoque);
      final sectorB = assignedSector(b.codSetorEstoque);

      // Priorizar produtos sem setor definido (aparecem primeiro)
      if (sectorA == null && sectorB != null) return -1;
      if (sectorA != null && sectorB == null) return 1;

      // Se usuário tem setor definido, agrupar produtos do mesmo setor
      if (userSectorCode != null && sectorA != null && sectorB != null) {
        final isASameUserSector = sectorA == userSectorCode;
        final isBSameUserSector = sectorB == userSectorCode;

        // Priorizar produtos do setor do usuário
        if (isASameUserSector && !isBSameUserSector) return -1;
        if (!isASameUserSector && isBSameUserSector) return 1;
      }

      // Dentro do mesmo grupo (sem setor / mesmo setor), ordenar por endereço
      return compareByAddress(a.enderecoDescricao, b.enderecoDescricao);
    });
  }

  /// Compara dois endereços usando ordenação natural (número inicial primeiro,
  /// depois alfabético). Centraliza a lógica que antes estava duplicada em
  /// múltiplos comparadores de sort recompilando a RegExp.
  ///
  /// Regra de ordenação preservada:
  /// 1. Ambos começam com número: compara numericamente.
  /// 2. Só um começa com número: o que começa com número vem primeiro.
  /// 3. Caso contrário: ordenação alfabética.
  static int compareByAddress(String? addressA, String? addressB) {
    final endA = addressA?.toLowerCase() ?? '';
    final endB = addressB?.toLowerCase() ?? '';

    final matchA = _leadingDigitsRegExp.firstMatch(endA);
    final matchB = _leadingDigitsRegExp.firstMatch(endB);

    // Se ambos começam com números, comparar numericamente
    if (matchA != null && matchB != null) {
      // Bug QQQQQQ: int.parse podia overflow se o regex \d+ casasse
      // string de 19+ digitos (limite int64). Usamos tryParse e
      // fallback para comparacao por comprimento (numeros maiores
      // tem mais digitos) seguido de string compare.
      final numA = int.tryParse(matchA.group(1)!);
      final numB = int.tryParse(matchB.group(1)!);
      if (numA != null && numB != null) {
        if (numA != numB) return numA.compareTo(numB);
      } else {
        final strA = matchA.group(1)!;
        final strB = matchB.group(1)!;
        if (strA.length != strB.length) return strA.length.compareTo(strB.length);
        final cmp = strA.compareTo(strB);
        if (cmp != 0) return cmp;
      }
    }

    // Se um começa com número e outro não, priorizar o que começa com número
    if (matchA != null && matchB == null) return -1;
    if (matchA == null && matchB != null) return 1;

    // Caso contrário, ordenar alfabeticamente
    return endA.compareTo(endB);
  }

  /// Encontra o próximo item a ser separado
  ///
  /// Considera a ordenação por setor de estoque e endereço
  static SeparateItemConsultationModel? findNextItemToPick(
    List<SeparateItemConsultationModel> items,
    bool Function(String itemId) isItemCompleted, {
    int? userSectorCode,
  }) {
    final sortedItems = sortItemsByAddress(items, userSectorCode: userSectorCode);
    return sortedItems.where((item) => !isItemCompleted(item.item)).firstOrNull;
  }

  /// Valida se o código de barras corresponde ao item esperado
  /// Verifica tanto os códigos principais quanto os códigos das unidades de medida
  static bool validateBarcode(String scannedBarcode, SeparateItemConsultationModel expectedItem) {
    final trimmedBarcode = scannedBarcode.trim();
    final expectedBarcode1 = expectedItem.codigoBarras?.trim();
    final expectedBarcode2 = expectedItem.codigoBarras2?.trim();

    // Verificar códigos principais
    if ((expectedBarcode1 != null && expectedBarcode1 == trimmedBarcode) ||
        (expectedBarcode2 != null && expectedBarcode2 == trimmedBarcode)) {
      return true;
    }

    // Verificar se o código está na lista de unidades de medida
    final unidadeEncontrada = expectedItem.buscarUnidadeMedidaPorCodigoBarras(trimmedBarcode);
    return unidadeEncontrada != null;
  }

  /// Valida se o código de prateleira corresponde ao endereço esperado
  static bool validateShelfBarcode(String scannedCode, SeparateItemConsultationModel item) {
    final trimmedCode = scannedCode.trim();
    final expectedCode = item.endereco?.trim();
    return expectedCode != null && expectedCode == trimmedCode;
  }

  /// Calcula o progresso de separação
  static double calculateProgress(int completedItems, int totalItems) {
    return totalItems > 0 ? completedItems / totalItems : 0.0;
  }

  /// Verifica se todos os itens foram completados
  static bool isPickingComplete(int completedItems, int totalItems) {
    return completedItems == totalItems && totalItems > 0;
  }
}
