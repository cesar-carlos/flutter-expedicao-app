import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';

class SituationFilterDialog extends StatefulWidget {
  final List<ExpeditionSituation> situacoes;
  final List<String> selectedSituacoes;

  const SituationFilterDialog({super.key, required this.situacoes, required this.selectedSituacoes});

  @override
  State<SituationFilterDialog> createState() => _SituationFilterDialogState();
}

class _SituationFilterDialogState extends State<SituationFilterDialog> {
  late List<String> _tempSelected;

  @override
  void initState() {
    super.initState();
    _tempSelected = List<String>.from(widget.selectedSituacoes);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Selecionar Situações'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: widget.situacoes.map((situacao) {
            final isSelected = _tempSelected.contains(situacao.code);
            return CheckboxListTile(
              title: Text(situacao.description),
              value: isSelected,
              onChanged: (bool? checked) {
                setState(() {
                  if (checked == true) {
                    _tempSelected.add(situacao.code);
                  } else {
                    _tempSelected.remove(situacao.code);
                  }
                });
              },
            );
          }).toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _tempSelected.clear();
            });
          },
          child: const Text('Limpar Todas'),
        ),
        TextButton(onPressed: () => DialogRoutes.close(context), child: const Text('Cancelar')),
        ElevatedButton(onPressed: () => DialogRoutes.close(context, _tempSelected), child: const Text('Aplicar')),
      ],
    );
  }
}
