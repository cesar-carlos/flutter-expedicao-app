import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/filter/separate_items_filters_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_items_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/separation/product_filter_sheet.dart';

class SeparateItemsFilterModal extends StatelessWidget {
  final SeparationItemsViewModel viewModel;

  const SeparateItemsFilterModal({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: viewModel,
    builder: (context, _) {
      final filters = viewModel.itemsFilters;
      return ProductFilterSheet(
        title: 'Filtros de Produtos',
        initial: (
          codProduto: filters.codProduto,
          codigoBarras: filters.codigoBarras,
          nomeProduto: filters.nomeProduto,
          enderecoDescricao: filters.enderecoDescricao,
          situacao: filters.situacao,
          setorEstoque: filters.setorEstoque,
        ),
        active: viewModel.hasActiveItemsFilters,
        loading: viewModel.isLoading,
        canSubmit: () => !viewModel.isLoading,
        availableSectors: viewModel.availableSectors,
        situacaoFilterOptions: viewModel.situacaoFilterOptions,
        loadSectors: viewModel.sectorsLoaded ? null : viewModel.loadAvailableSectors,
        onClear: viewModel.clearItemsFilters,
        onApply: (criteria) => viewModel.applyItemsFilters(
          SeparateItemsFiltersModel(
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
