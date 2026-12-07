import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';

class StockShortageButton extends StatelessWidget {
  final SeparateItemConsultationModel item;
  final CardPickingViewModel viewModel;
  const StockShortageButton({super.key, required this.item, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    if (!StockShortageFeature.isEnabled) return const SizedBox.shrink();
    final cart = viewModel.cart;
    final hasShortage = (item.quantidadeFaltaEstoque ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.shortageCoverage != null)
          Text(
            'Solicitado: ${item.shortageCoverage!.demand.wireValue} • Separado: ${item.shortageCoverage!.physical.wireValue}\nFalta: ${item.shortageCoverage!.shortage.wireValue} • Restante: ${item.shortageCoverage!.remaining}',
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.inventory_2_outlined),
          label: Text(hasShortage ? 'Alterar falta (${item.quantidadeFaltaEstoque})' : 'Informar falta'),
          onPressed:
              cart == null ||
                  !viewModel.isCartInSeparationStatus ||
                  viewModel.isSavingCart ||
                  viewModel.isShortageScreenOpen ||
                  viewModel.hasPendingOperations
              ? null
              : () async {
                  if (viewModel.isShortageScreenOpen || viewModel.hasPendingOperations) return;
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
                },
        ),
      ],
    );
  }
}
