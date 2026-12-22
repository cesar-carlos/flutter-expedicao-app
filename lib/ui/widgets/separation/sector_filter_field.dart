import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';

class SectorFilterField extends StatefulWidget {
  const SectorFilterField({
    super.key,
    required this.sectors,
    required this.selected,
    required this.onChanged,
    this.load,
  });
  final List<ExpeditionSectorStockModel> sectors;
  final ExpeditionSectorStockModel? selected;
  final ValueChanged<ExpeditionSectorStockModel?> onChanged;
  // O pai remove o carregador somente após uma consulta bem-sucedida.
  final Future<void> Function()? load;

  static ExpeditionSectorStockModel? match(
    List<ExpeditionSectorStockModel> sectors,
    ExpeditionSectorStockModel? selected,
  ) => sectors.where((sector) => sector == selected).firstOrNull;

  @override
  State<SectorFilterField> createState() => _SectorFilterFieldState();
}

class _SectorFilterFieldState extends State<SectorFilterField> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.load != null) unawaited(_load());
  }

  Future<void> _load() async {
    final load = widget.load;
    if (load == null || _loading) return;
    setState(() => _loading = true);
    try {
      await load();
    } catch (error, stack) {
      AppLogger.warning('Falha ao carregar setores', tag: 'SectorFilterField', error: error, stackTrace: stack);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.load != null) {
      if (_loading) {
        return const Column(children: [Text('Carregando setores…'), SizedBox(height: 8), LinearProgressIndicator()]);
      }
      return Column(
        children: [
          const Text('Não foi possível carregar os setores.'),
          TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Tentar novamente')),
        ],
      );
    }
    final selected = SectorFilterField.match(widget.sectors, widget.selected);
    return DropdownButtonFormField<ExpeditionSectorStockModel?>(
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Setor de Estoque',
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.business),
        helperText: widget.sectors.isEmpty
            ? 'Nenhum setor disponível'
            : widget.selected != null && selected == null
            ? 'Setor salvo indisponível'
            : null,
      ),
      initialValue: selected,
      items: [
        const DropdownMenuItem<ExpeditionSectorStockModel?>(value: null, child: Text('Todos os setores')),
        for (final sector in widget.sectors)
          DropdownMenuItem<ExpeditionSectorStockModel?>(
            value: sector,
            child: Text(sector.descricao, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: widget.onChanged,
    );
  }
}
