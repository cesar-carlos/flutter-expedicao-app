import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/presentation/viewmodels/stock_shortage_viewmodel.dart';

class StockShortageScreen extends StatefulWidget {
  final StockShortageViewModel viewModel;
  final StockShortageLine line;
  final Map<String, dynamic> selection;
  final bool correction;
  final String productName;
  const StockShortageScreen({
    super.key,
    required this.viewModel,
    required this.line,
    required this.selection,
    required this.correction,
    required this.productName,
  });
  @override
  State<StockShortageScreen> createState() => _StockShortageScreenState();
}

class _StockShortageScreenState extends State<StockShortageScreen> {
  final _quantity = TextEditingController();
  final _reason = TextEditingController();
  final _form = GlobalKey<FormState>();
  StockShortageContext? _displayed;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_changed);
    widget.viewModel.load(widget.line, correction: widget.correction);
  }

  void _changed() {
    final current = widget.viewModel.context;
    if (current != null && !identical(current, _displayed)) {
      _displayed = current;
      if (widget.viewModel.isCorrection) _quantity.text = current.shortage.wireValue.replaceAll('.', ',');
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_changed);
    widget.viewModel.dispose();
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final data = vm.context;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !vm.busy,
      child: Scaffold(
        appBar: AppBar(title: Text(vm.isCorrection ? 'Alterar falta de estoque' : 'Informar falta de estoque')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(widget.productName, style: Theme.of(context).textTheme.titleLarge),
                  Text('Separação ${widget.line.separation} • Item ${widget.line.item}'),
                  const SizedBox(height: 16),
                  if (vm.busy) const LinearProgressIndicator(),
                  if (data != null) ...[
                    Text('Produto ${data.product} • Unidade ${data.unit} • Local ${data.location}'),
                    Text('Carrinho ${data.correctionFields['CodCarrinho'] ?? widget.selection['CodCarrinho']}'),
                    const SizedBox(height: 12),
                    Text(
                      'Solicitado: ${data.demand.wireValue}\nSeparado: ${data.physical.wireValue}\nFalta atual: ${data.shortage.wireValue}',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _quantity,
                      enabled: !vm.busy && vm.pending == null && !vm.saved,
                      decoration: InputDecoration(
                        labelText: vm.isCorrection ? 'Novo total da falta' : 'Total não encontrado',
                        helperText: 'Informe o total. O valor não será somado à falta atual.',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.next,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return 'Informe o total não encontrado.';
                        try {
                          final total = StockShortageQuantity.parse(value, localized: true);
                          return total.fitsDemand(physical: data.physical, demand: data.demand)
                              ? null
                              : 'Informe um total positivo dentro do saldo disponível. Zero deve ser cancelado pela lixeira.';
                        } on AppFailure catch (error) {
                          return error.userMessage;
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _reason,
                      enabled: !vm.busy && vm.pending == null && !vm.saved,
                      decoration: const InputDecoration(labelText: 'Motivo'),
                      maxLength: 1000,
                      minLines: 2,
                      maxLines: 4,
                      validator: (value) => value == null || value.trim().isEmpty ? 'Informe o motivo.' : null,
                    ),
                  ],
                  if (vm.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        vm.error!,
                        style: TextStyle(color: colors.error),
                        semanticsLabel: vm.error,
                      ),
                    ),
                  if (vm.saved) ...[
                    const Text('Falta salva. Volte ao picking para atualizar os dados.'),
                    FilledButton(onPressed: () => context.pop(true), child: const Text('Voltar ao picking')),
                  ] else if (vm.pending != null || data != null)
                    FilledButton(
                      onPressed: vm.busy
                          ? null
                          : () {
                              if (vm.pending != null || _form.currentState!.validate()) {
                                FocusScope.of(context).unfocus();
                                vm.save(
                                  widget.line,
                                  input: _quantity.text,
                                  reason: _reason.text,
                                  selection: widget.selection,
                                );
                              }
                            },
                      child: Text(
                        vm.pending != null
                            ? 'Verificar / reenviar operação'
                            : vm.isCorrection
                            ? 'Salvar alteração'
                            : 'Registrar falta',
                      ),
                    )
                  else if (!vm.busy)
                    OutlinedButton(
                      onPressed: () => vm.load(widget.line, correction: vm.isCorrection),
                      child: const Text('Recarregar contexto'),
                    ),
                  if (vm.pending != null)
                    const Text('Sair desta tela não cancela o pedido enviado. A pendência será preservada.'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
