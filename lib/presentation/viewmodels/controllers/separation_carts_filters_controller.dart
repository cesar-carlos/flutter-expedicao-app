import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/filter/carts_filters_model.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/services/i_filters_storage_service.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/persisted_filters.dart';

/// Controller responsável pelos filtros de carrinhos da tela de itens da
/// separação.
///
/// Extraído de [SeparationItemsViewModel] para isolar:
/// - Estado do filtro ativo ([CartsFiltersModel])
/// - Persistência (load/save/clear via [IFiltersStorageService])
/// - Tradução do filtro para `QueryBuilder` (sem a situação, que é
///   aplicada em memória)
/// - Filtragem em memória por situação (`applySituacaoLocal`)
///
/// Não é `ChangeNotifier`: o ViewModel proprietário continua responsável
/// por orquestrar o fluxo (recarregar a lista) e chamar `notifyListeners`.
class SeparationCartsFiltersController {
  final PersistedFilters<CartsFiltersModel> _filters;

  SeparationCartsFiltersController({required IFiltersStorageService storage})
    : _filters = PersistedFilters(
        empty: const CartsFiltersModel(),
        read: storage.loadCartsFilters,
        write: storage.saveCartsFilters,
        remove: storage.clearCartsFilters,
      );

  CartsFiltersModel get current => _filters.current;
  bool get hasActive => current.isNotEmpty;

  Future<void> loadSavedAndApplyToQuery(QueryBuilder queryBuilder) async {
    await _filters.restore();
    applyToQueryWithoutSituacao(queryBuilder);
  }

  Future<void> apply(CartsFiltersModel filters) => _filters.apply(filters);
  Future<void> clear() => _filters.clear();

  void applyToQueryWithoutSituacao(QueryBuilder queryBuilder) {
    if (current.codCarrinho != null) {
      queryBuilder.like('CodCarrinho', current.codCarrinho!);
    }
    if (current.nomeCarrinho != null) {
      queryBuilder.like('NomeCarrinho', current.nomeCarrinho!);
    }
    if (current.codigoBarrasCarrinho != null) {
      queryBuilder.like('CodigoBarrasCarrinho', current.codigoBarrasCarrinho!);
    }
    if (current.nomeUsuarioInicio != null) {
      queryBuilder.like('NomeUsuarioInicio', current.nomeUsuarioInicio!);
    }
    if (current.dataInicioInicial != null) {
      queryBuilder.greaterThan('DataInicio', current.dataInicioInicial!.toIso8601String());
    }
    if (current.dataInicioFinal != null) {
      queryBuilder.lessThan('DataInicio', current.dataInicioFinal!.toIso8601String());
    }
    final grouping = current.carrinhoAgrupador;
    if (grouping != null) queryBuilder.equals('CarrinhoAgrupador', grouping.code);
  }

  List<ExpeditionCartRouteInternshipConsultationModel> applySituacaoLocal(
    List<ExpeditionCartRouteInternshipConsultationModel> carts,
  ) {
    if (current.situacoes == null || current.situacoes!.isEmpty) {
      return carts;
    }

    return carts.where((cart) {
      final cartSituacao = cart.situacao.code;
      return current.situacoes!.contains(cartSituacao);
    }).toList();
  }
}
