import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';

class StockShortageAction {
  final SeparateItemConsultationModel? item;
  final CardPickingViewModel viewModel;

  const StockShortageAction({required this.item, required this.viewModel});

  bool get enabled =>
      StockShortageFeature.isEnabled &&
      item != null &&
      viewModel.cart != null &&
      viewModel.isCartInSeparationStatus &&
      !viewModel.isLoading &&
      !viewModel.hasError &&
      !viewModel.isSavingCart &&
      !viewModel.isShortageScreenOpen &&
      !viewModel.hasPendingOperations;

  String get label => (item?.quantidadeFaltaEstoque ?? 0) > 0 ? 'Alterar falta' : 'Informar falta';

  Future<void> open(BuildContext context) async {
    if (!enabled) return;
    final item = this.item!;
    final cart = viewModel.cart!;
    final hasShortage = (item.quantidadeFaltaEstoque ?? 0) > 0;
    FocusScope.of(context).unfocus();
    viewModel.setShortageScreenOpen(true);
    try {
      final saved = await context.push<bool>(
        '/home/stock-shortage',
        extra: <String, dynamic>{
          'company': item.codEmpresa,
          'separation': item.codSepararEstoque,
          'item': item.item,
          'cart': cart.codCarrinho,
          'route': cart.codCarrinhoPercurso,
          'stage': cart.item,
          'correction': hasShortage,
          'name': item.nomeProduto,
        },
      );
      await viewModel.refresh();
      if (saved == true && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              viewModel.hasError
                  ? 'Falta salva; não foi possível atualizar os dados. Recarregue o picking.'
                  : 'Falta salva e dados atualizados.',
            ),
          ),
        );
      }
    } finally {
      viewModel.setShortageScreenOpen(false);
    }
  }
}
