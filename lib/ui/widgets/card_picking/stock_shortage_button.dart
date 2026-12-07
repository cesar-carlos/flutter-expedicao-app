import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/config/stock_shortage_feature.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/card_picking/stock_shortage_action.dart';

class StockShortageButton extends StatelessWidget {
  final SeparateItemConsultationModel item;
  final CardPickingViewModel viewModel;
  const StockShortageButton({super.key, required this.item, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    if (!StockShortageFeature.isEnabled) return const SizedBox.shrink();
    final action = StockShortageAction(item: item, viewModel: viewModel);
    final hasShortage = (item.quantidadeFaltaEstoque ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.shortageCoverage != null)
          Text(
            'Solicitado: ${item.shortageCoverage!.demand.wireValue.replaceAll('.', ',')} • Separado: ${item.shortageCoverage!.physical.wireValue.replaceAll('.', ',')}\nFalta: ${item.shortageCoverage!.shortage.wireValue.replaceAll('.', ',')} • Restante: ${item.shortageCoverage!.remaining.replaceAll('.', ',')}',
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.inventory_2_outlined),
          label: Text(
            hasShortage
                ? 'Alterar falta (${item.quantidadeFaltaEstoque.toString().replaceAll('.', ',')})'
                : 'Informar falta',
          ),
          onPressed: action.enabled ? () => action.open(context) : null,
        ),
      ],
    );
  }
}
