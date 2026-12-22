import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/separation_item_status.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_sheet.dart';

typedef ProductCriteria = ({
  String? codProduto,
  String? codigoBarras,
  String? nomeProduto,
  String? enderecoDescricao,
  SeparationItemStatus? situacao,
  ExpeditionSectorStockModel? setorEstoque,
});

class ProductFilterSheet extends StatefulWidget {
  const ProductFilterSheet({
    super.key,
    required this.title,
    required this.initial,
    required this.active,
    required this.loading,
    required this.availableSectors,
    required this.situacaoFilterOptions,
    required this.onApply,
    required this.onClear,
    this.loadSectors,
    this.canSubmit,
    this.maxHeight,
    this.spacing = 16,
  });
  final String title;
  final ProductCriteria initial;
  final bool active;
  final bool loading;
  final bool Function()? canSubmit;
  final List<ExpeditionSectorStockModel> availableSectors;
  final List<SeparationItemStatus> situacaoFilterOptions;
  final Future<void> Function(ProductCriteria) onApply;
  final Future<void> Function() onClear;
  final Future<void> Function()? loadSectors;
  final double? maxHeight;
  final double spacing;

  @override
  State<ProductFilterSheet> createState() => _ProductFilterSheetState();
}

class _ProductFilterSheetState extends State<ProductFilterSheet> {
  late final TextEditingController _codProdutoController;
  late final TextEditingController _codigoBarrasController;
  late final TextEditingController _nomeProdutoController;
  late final TextEditingController _enderecoDescricaoController;
  SeparationItemStatus? _selectedSituacao;
  ExpeditionSectorStockModel? _selectedSetorEstoque;

  @override
  void initState() {
    super.initState();

    _codProdutoController = TextEditingController(text: widget.initial.codProduto ?? '');
    _codigoBarrasController = TextEditingController(text: widget.initial.codigoBarras ?? '');
    _nomeProdutoController = TextEditingController(text: widget.initial.nomeProduto ?? '');
    _enderecoDescricaoController = TextEditingController(text: widget.initial.enderecoDescricao ?? '');
    _selectedSituacao = widget.initial.situacao;
    _selectedSetorEstoque = widget.initial.setorEstoque;

    final load = widget.loadSectors;
    if (load != null) unawaited(_run(load));
  }

  ExpeditionSectorStockModel? get _matchingSector =>
      widget.availableSectors.where((sector) => sector == _selectedSetorEstoque).firstOrNull;

  @override
  void dispose() {
    _codProdutoController.dispose();
    _codigoBarrasController.dispose();
    _nomeProdutoController.dispose();
    _enderecoDescricaoController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final title = widget.title;
    try {
      await action();
    } catch (e, stack) {
      AppLogger.warning('Falha nos filtros de produtos', tag: title, error: e, stackTrace: stack);
    }
  }

  String? _value(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _apply() {
    final criteria = (
      codProduto: _value(_codProdutoController),
      codigoBarras: _value(_codigoBarrasController),
      nomeProduto: _value(_nomeProdutoController),
      enderecoDescricao: _value(_enderecoDescricaoController),
      situacao: _selectedSituacao,
      setorEstoque: widget.availableSectors.isEmpty ? _selectedSetorEstoque : _matchingSector,
    );
    unawaited(_run(() => widget.onApply(criteria)));
  }

  void _clear() {
    unawaited(_run(widget.onClear));
  }

  @override
  Widget build(BuildContext context) => FilterSheet(
    title: widget.title,
    active: widget.active,
    loading: widget.loading,
    canSubmit: widget.canSubmit,
    spacing: widget.spacing,
    maxHeight: widget.maxHeight,
    onClear: _clear,
    onApply: _apply,
    child: Column(
      children: [
        TextField(
          controller: _codProdutoController,
          decoration: const InputDecoration(
            labelText: 'Código do Produto',
            hintText: 'Ex: 12345',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.tag),
          ),
          keyboardType: TextInputType.number,
        ),

        const SizedBox(height: 16),

        TextField(
          controller: _codigoBarrasController,
          decoration: const InputDecoration(
            labelText: 'Código de Barras',
            hintText: 'Ex: 7891234567890',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.qr_code),
          ),
        ),

        const SizedBox(height: 16),

        TextField(
          controller: _nomeProdutoController,
          decoration: const InputDecoration(
            labelText: 'Nome do Produto',
            hintText: 'Ex: Produto ABC',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.inventory),
          ),
        ),

        const SizedBox(height: 16),

        TextField(
          controller: _enderecoDescricaoController,
          decoration: const InputDecoration(
            labelText: 'Endereço/Descrição',
            hintText: 'Ex: A1-B2-C3',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.location_on),
          ),
        ),

        const SizedBox(height: 16),

        DropdownButtonFormField<SeparationItemStatus?>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Situação', border: OutlineInputBorder()),
          initialValue: _selectedSituacao,
          items: [
            const DropdownMenuItem<SeparationItemStatus?>(value: null, child: Text('Todos')),
            ...widget.situacaoFilterOptions.map((situacao) {
              return DropdownMenuItem<SeparationItemStatus?>(
                value: situacao,
                child: Row(
                  children: [
                    Icon(Icons.circle, color: situacao.color, size: 12),
                    const SizedBox(width: 8),
                    Flexible(child: Text(situacao.description, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              );
            }),
          ],
          onChanged: (situacao) {
            setState(() {
              _selectedSituacao = situacao;
            });
          },
        ),

        const SizedBox(height: 16),

        DropdownButtonFormField<ExpeditionSectorStockModel?>(
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Setor de Estoque',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.business),
          ),
          initialValue: _matchingSector,
          items: [
            const DropdownMenuItem<ExpeditionSectorStockModel?>(value: null, child: Text('Todos os setores')),
            ...widget.availableSectors.map((setor) {
              return DropdownMenuItem<ExpeditionSectorStockModel?>(
                value: setor,
                child: Text(setor.descricao, overflow: TextOverflow.ellipsis),
              );
            }),
          ],
          onChanged: (setor) {
            setState(() {
              _selectedSetorEstoque = setor;
            });
          },
        ),
      ],
    ),
  );
}
