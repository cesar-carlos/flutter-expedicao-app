import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/filter/pending_products_filters_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/separation/product_filter_sheet.dart';

class PendingProductsFilterModal extends StatelessWidget {
  final CardPickingViewModel viewModel;

  const PendingProductsFilterModal({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: viewModel,
    builder: (context, _) {
      final filters = viewModel.filters;
      return ProductFilterSheet(
        title: 'Filtros de Produtos Pendentes',
        initial: (
          codProduto: filters.codProduto,
          codigoBarras: filters.codigoBarras,
          nomeProduto: filters.nomeProduto,
          enderecoDescricao: filters.enderecoDescricao,
          situacao: filters.situacao,
          setorEstoque: filters.setorEstoque,
        ),
        active: viewModel.hasActiveFilters,
        loading: viewModel.isLoading,
        canSubmit: () => !viewModel.isLoading,
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        spacing: 24,
        availableSectors: viewModel.availableSectors,
        situacaoFilterOptions: viewModel.situacaoFilterOptions,
        loadSectors: viewModel.sectorsLoaded ? null : viewModel.loadAvailableSectors,
        onClear: viewModel.clearFilters,
        onApply: (criteria) => viewModel.applyFilters(
          PendingProductsFiltersModel(
            codProduto: criteria.codProduto,
            codigoBarras: criteria.codigoBarras,
            nomeProduto: criteria.nomeProduto,
            enderecoDescricao: criteria.enderecoDescricao,
            situacao: criteria.situacao,
            setorEstoque: criteria.setorEstoque,
          ),
        ),
      );
    },
  );
}
