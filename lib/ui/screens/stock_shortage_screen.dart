import 'dart:async';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_coverage.dart';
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
      final initialQuantity = widget.viewModel.isCorrection
          ? current.shortage.wireValue
          : StockShortageCoverage(
              demand: current.demand,
              physical: current.physical,
              shortage: current.shortage,
            ).remaining;
      _quantity.text = initialQuantity.replaceAll('.', ',');
      _reason.text = widget.viewModel.isCorrection ? current.reason ?? '' : '';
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
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.smallPadding,
              vertical: UIConstants.defaultPadding,
            ),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ShortageProductSummary(
                    productName: widget.productName,
                    line: widget.line,
                    data: data,
                    cart: data?.correctionFields['CodCarrinho'] ?? widget.selection['CodCarrinho'],
                  ),
                  const SizedBox(height: UIConstants.defaultPadding),
                  if (vm.busy) const LinearProgressIndicator(),
                  if (data != null) ...[
                    Text(
                      'Detalhes da falta',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: UIConstants.defaultPadding),
                    TextFormField(
                      controller: _quantity,
                      enabled: !vm.busy && vm.pending == null && !vm.saved,
                      decoration: InputDecoration(
                        labelText: vm.isCorrection ? 'Novo total da falta' : 'Total não encontrado',
                        helperText: 'Informe o total. O valor não será somado à falta atual.',
                        helperMaxLines: 3,
                        errorMaxLines: 4,
                        filled: true,
                        fillColor: colors.surfaceContainerLowest,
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
                      decoration: InputDecoration(
                        labelText: 'Motivo / observação',
                        hintText: 'Descreva o motivo da falta e os detalhes encontrados na separação.',
                        alignLabelWithHint: true,
                        filled: true,
                        fillColor: colors.surfaceContainerLowest,
                        contentPadding: const EdgeInsets.all(UIConstants.defaultPadding),
                      ),
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      maxLength: 1000,
                      minLines: 5,
                      maxLines: 8,
                      validator: (value) => value == null || value.trim().isEmpty ? 'Informe o motivo.' : null,
                    ),
                  ],
                  const SizedBox(height: UIConstants.smallPadding),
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
                    Text(
                      vm.deletionVerified
                          ? 'Marca removida. Saldos e carrinho conferidos.'
                          : 'Falta aplicada. Saldos e carrinho conferidos.',
                    ),
                    FilledButton(
                      onPressed: () =>
                          context.pop(vm.deletionVerified ? StockShortageResult.removed : StockShortageResult.applied),
                      child: const Text('Voltar ao picking'),
                    ),
                  ] else if (vm.pending != null || data != null)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(UIConstants.defaultButtonHeight),
                      ),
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
                            ? 'Verificar operação'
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

class _ShortageProductSummary extends StatelessWidget {
  final String productName;
  final StockShortageLine line;
  final StockShortageContext? data;
  final Object? cart;

  const _ShortageProductSummary({
    required this.productName,
    required this.line,
    required this.data,
    required this.cart,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = data;
    return Container(
      padding: const EdgeInsets.all(UIConstants.defaultPadding),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(UIConstants.defaultBorderRadius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Separação ${line.separation} • Item ${line.item}',
            style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: UIConstants.smallPadding),
          Text(productName, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          if (current != null) ...[
            const SizedBox(height: UIConstants.smallPadding),
            Text(
              'Produto ${current.product} • Unidade ${current.unit} • Local ${current.location}',
              style: theme.textTheme.bodyMedium,
            ),
            Text('Carrinho $cart', style: theme.textTheme.bodyMedium),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: UIConstants.smallPadding),
              child: Divider(height: 1),
            ),
            Wrap(
              spacing: UIConstants.largePadding,
              runSpacing: UIConstants.smallPadding,
              children: [
                _ShortageBalance(label: 'Solicitado', value: current.demand.wireValue),
                _ShortageBalance(label: 'Separado', value: current.physical.wireValue),
                _ShortageBalance(label: 'Falta atual', value: current.shortage.wireValue),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ShortageBalance extends StatelessWidget {
  final String label;
  final String value;

  const _ShortageBalance({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        Text(value.replaceAll('.', ','), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      ],
    );
  }
}

class ShortageRecoveryNotices extends StatefulWidget {
  const ShortageRecoveryNotices({super.key, required this.results, required this.auth, required this.socket});
  final Stream<RecoveryNotice> results;
  final Listenable auth;
  final Listenable socket;
  @override
  State<ShortageRecoveryNotices> createState() => _ShortageRecoveryNoticesState();
}

class _ShortageRecoveryNoticesState extends State<ShortageRecoveryNotices> {
  final _queue = <RecoveryNotice>[];
  late final StreamSubscription<RecoveryNotice> _subscription;
  bool _saving = false;
  String? _failed;

  Future<void> _acknowledge(RecoveryNotice result) async {
    if (_saving || !result.current()) return;
    setState(() => _saving = true);
    try {
      await result.acknowledge();
      if (mounted) setState(() => _queue.remove(result));
    } catch (_) {
      if (mounted) setState(() => _failed = result.key);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _subscription = widget.results.listen((result) {
      if (!mounted || !result.current()) return;
      setState(() {
        _queue.removeWhere((entry) => !entry.current());
        if (!_queue.any((entry) => entry.key == result.key)) _queue.add(result);
      });
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.auth, widget.socket]),
    builder: (context, child) {
      _queue.removeWhere((entry) => !entry.current());
      if (_queue.isEmpty) return const SizedBox.shrink();
      final result = _queue.first;
      final line = result.line;
      return SafeArea(
        top: false,
        child: Material(
          elevation: 6,
          child: ListTile(
            title: Text(result.outcome.title),
            subtitle: Text('Separação ${line.separation}, item ${line.item}. Saldos e carrinho conferidos.'),
            trailing: TextButton(
              onPressed: _saving ? null : () => _acknowledge(result),
              child: Text(_failed == result.key ? 'Tentar novamente' : 'Entendi'),
            ),
          ),
        ),
      );
    },
  );
}
