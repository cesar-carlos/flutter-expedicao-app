import 'package:data7_expedicao/domain/models/filter/separate_items_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/persisted_filters.dart';

/// Controller responsável pelos filtros de itens (produtos) da tela de
/// itens da separação.
///
/// Extraído de [SeparationItemsViewModel] para isolar:
/// - Estado do filtro ativo ([SeparateItemsFiltersModel])
/// - Persistência (load/save/clear via [IFiltersStorageService])
/// - Tradução do filtro para `QueryBuilder` (campos enviados ao backend)
/// - Filtragem em memória por situação (`applySituacaoLocal`)
///
/// Não é `ChangeNotifier`: o ViewModel proprietário continua responsável
/// por orquestrar o fluxo (recarregar a lista) e chamar `notifyListeners`.
class SeparationItemsFiltersController {
  final PersistedFilters<SeparateItemsFiltersModel> _filters;

  SeparationItemsFiltersController({required IFiltersStorageService storage})
    : _filters = PersistedFilters(
        empty: const SeparateItemsFiltersModel(),
        read: storage.loadSeparateItemsFilters,
        write: storage.saveSeparateItemsFilters,
        remove: storage.clearSeparateItemsFilters,
      );

  SeparateItemsFiltersModel get current => _filters.current;
  bool get hasActive => current.isNotEmpty;

  Future<void> loadSavedAndApplyToQuery(QueryBuilder queryBuilder) async {
    await _filters.restore();
    applyToQuery(queryBuilder);
  }

  Future<void> apply(SeparateItemsFiltersModel filters) => _filters.apply(filters);
  Future<void> clear() => _filters.clear();

  void applyToQuery(QueryBuilder queryBuilder) {
    if (current.codProduto != null) {
      queryBuilder.like('CodProduto', current.codProduto!);
    }
    if (current.codigoBarras != null) {
      queryBuilder.like('CodigoBarras', current.codigoBarras!);
    }
    if (current.nomeProduto != null) {
      queryBuilder.like('NomeProduto', current.nomeProduto!);
    }
    if (current.enderecoDescricao != null) {
      queryBuilder.like('EnderecoDescricao', current.enderecoDescricao!);
    }
    if (current.setorEstoque != null) {
      queryBuilder.equals('CodSetorEstoque', current.setorEstoque!.codSetorEstoque.toString());
    }
  }

  List<SeparateItemConsultationModel> applySituacaoLocal(List<SeparateItemConsultationModel> items) {
    if (current.situacao == null) {
      return items;
    }

    return items.where((item) {
      final itemSituacao = item.situacaoSeparacao;
      return itemSituacao == current.situacao;
    }).toList();
  }
}
