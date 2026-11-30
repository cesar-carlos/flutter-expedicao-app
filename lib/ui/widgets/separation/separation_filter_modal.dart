import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_viewmodel.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';

class SeparationFilterModal extends StatefulWidget {
  const SeparationFilterModal({super.key});

  @override
  State<SeparationFilterModal> createState() => _SeparationFilterModalState();
}

class _SeparationFilterModalState extends State<SeparationFilterModal> {
  late TextEditingController _codSepararEstoqueController;
  late TextEditingController _codOrigemController;
  String? _selectedOrigem;
  List<String> _selectedSituacoes = [];
  DateTime? _selectedDate;
  ExpeditionSectorStockModel? _selectedSetorEstoque;

  @override
  void initState() {
    super.initState();
    final viewModel = context.read<SeparationViewModel>();

    _codSepararEstoqueController = TextEditingController(text: viewModel.codSepararEstoqueFilter ?? '');
    _codOrigemController = TextEditingController(text: viewModel.codOrigemFilter ?? '');
    _selectedOrigem = viewModel.origemFilter;
    _selectedSituacoes = viewModel.situacoesFilter ?? [];
    _selectedDate = viewModel.dataEmissaoFilter;
    _selectedSetorEstoque = viewModel.setorEstoqueFilter;

    if (!viewModel.sectorsLoaded) {
      viewModel.loadAvailableSectors().then((_) {
        if (mounted) {
          setState(() {
            _syncSelectedSector();
          });
        }
      });
    } else {
      _syncSelectedSector();
    }
  }

  void _syncSelectedSector() {
    final viewModel = context.read<SeparationViewModel>();
    if (_selectedSetorEstoque != null && viewModel.availableSectors.isNotEmpty) {
      final matchingSector = viewModel.availableSectors.cast<ExpeditionSectorStockModel?>().firstWhere(
        (sector) => sector != null && sector == _selectedSetorEstoque,
        orElse: () => null,
      );

      if (matchingSector != null) {
        _selectedSetorEstoque = matchingSector;
      }
    }
  }

  @override
  void dispose() {
    _codSepararEstoqueController.dispose();
    _codOrigemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.filter_alt, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Filtros de Separação',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Consumer<SeparationViewModel>(
                  builder: (context, viewModel, child) {
                    if (viewModel.hasActiveFilters) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Ativos',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
                const SizedBox(width: 8),
                IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
              ],
            ),

            const SizedBox(height: 24),

            TextField(
              controller: _codSepararEstoqueController,
              decoration: const InputDecoration(
                labelText: 'Código de Separação',
                hintText: 'Ex: 12345',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.tag),
              ),
              keyboardType: TextInputType.number,
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: _selectedOrigem,
              decoration: const InputDecoration(
                labelText: 'Origem',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.source),
              ),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('Todas as origens')),
                ...ExpeditionOrigem.values.map(
                  (origem) => DropdownMenuItem<String>(value: origem.code, child: Text(origem.description)),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedOrigem = value;
                });
              },
            ),

            const SizedBox(height: 16),

            TextField(
              controller: _codOrigemController,
              decoration: const InputDecoration(
                labelText: 'Código de Origem',
                hintText: 'Ex: 123',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.numbers),
              ),
              keyboardType: TextInputType.number,
            ),

            const SizedBox(height: 16),

            InkWell(
              onTap: () {
                unawaited(
                  _showSituacoesDialog(context).catchError((Object e, StackTrace s) {
                    AppLogger.warning(
                      'Falha ao abrir seleção de situações (filtro separação)',
                      tag: 'SeparationFilterModal',
                      error: e,
                      stackTrace: s,
                    );
                  }),
                );
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Situação',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.info),
                  suffixIcon: Icon(Icons.arrow_drop_down),
                ),
                child: Text(
                  _selectedSituacoes.isEmpty ? 'Todas as situações' : '${_selectedSituacoes.length} selecionada(s)',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),

            const SizedBox(height: 16),

            Consumer<SeparationViewModel>(
              builder: (context, viewModel, child) {
                return DropdownButtonFormField<ExpeditionSectorStockModel?>(
                  decoration: const InputDecoration(
                    labelText: 'Setor de Estoque',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.business),
                  ),
                  initialValue: _getValidSelectedSector(viewModel),
                  items: [
                    const DropdownMenuItem<ExpeditionSectorStockModel?>(value: null, child: Text('Todos os setores')),
                    ...viewModel.availableSectors.map((setor) {
                      return DropdownMenuItem<ExpeditionSectorStockModel?>(value: setor, child: Text(setor.descricao));
                    }),
                  ],
                  onChanged: (setor) {
                    setState(() {
                      _selectedSetorEstoque = setor;
                    });
                  },
                );
              },
            ),

            const SizedBox(height: 16),

            InkWell(
              onTap: () => _selectDate(context),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Data de Emissão',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.calendar_today),
                  suffixIcon: Icon(Icons.arrow_drop_down),
                ),
                child: Text(
                  _selectedDate != null ? _formatDate(_selectedDate!) : 'Selecionar data',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ),

            const SizedBox(height: 24),

            Consumer<SeparationViewModel>(
              builder: (context, viewModel, child) {
                return Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: viewModel.isLoading ? null : _clearFilters,
                        child: const Text('Limpar Filtros'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: viewModel.isLoading ? null : _applyFilters,
                        child: viewModel.isLoading
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Aplicar Filtros'),
                      ),
                    ),
                  ],
                );
              },
            ),

            SizedBox(height: MediaQuery.of(context).viewInsets.bottom),
          ],
        ),
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    ).catchError((Object e, StackTrace s) {
      AppLogger.warning(
        'Falha ao exibir seletor de data (filtro separações)',
        tag: 'SeparationFilterModal',
        error: e,
        stackTrace: s,
      );
      return null;
    });

    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  void _clearFilters() {
    setState(() {
      _codSepararEstoqueController.clear();
      _codOrigemController.clear();
      _selectedOrigem = null;
      _selectedSituacoes = [];
      _selectedDate = null;
      _selectedSetorEstoque = null;
    });

    final viewModel = context.read<SeparationViewModel>();
    unawaited(
      viewModel.clearFilters().catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao limpar filtros de separação',
          tag: 'SeparationFilterModal',
          error: e,
          stackTrace: s,
        );
      }),
    );
    Navigator.of(context).pop();
  }

  void _applyFilters() {
    final viewModel = context.read<SeparationViewModel>();

    viewModel.setCodSepararEstoqueFilter(_codSepararEstoqueController.text);
    viewModel.setOrigemFilter(_selectedOrigem);
    viewModel.setCodOrigemFilter(_codOrigemController.text);
    viewModel.setSituacoesFilter(_selectedSituacoes.isEmpty ? null : _selectedSituacoes);
    viewModel.setDataEmissaoFilter(_selectedDate);
    viewModel.setSetorEstoqueFilter(_selectedSetorEstoque);

    Navigator.of(context).pop();
    unawaited(
      viewModel.applyFilters().catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao aplicar filtros de separação',
          tag: 'SeparationFilterModal',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  Future<void> _showSituacoesDialog(BuildContext context) async {
    final situacoes = _getFilteredSituations();

    if (!mounted) return;

    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) =>
          _MultiSelectSituacoesDialog(situacoes: situacoes, selectedSituacoes: _selectedSituacoes),
    ).catchError((Object e, StackTrace s) {
      AppLogger.warning(
        'Falha ao exibir seleção de situações (filtro separações)',
        tag: 'SeparationFilterModal',
        error: e,
        stackTrace: s,
      );
      return null;
    });

    if (result != null && mounted) {
      setState(() {
        _selectedSituacoes = result;
      });
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  ExpeditionSectorStockModel? _getValidSelectedSector(SeparationViewModel viewModel) {
    if (_selectedSetorEstoque == null) return null;

    if (viewModel.availableSectors.isEmpty) {
      return null;
    }

    final matchingSector = viewModel.availableSectors.cast<ExpeditionSectorStockModel?>().firstWhere(
      (sector) => sector != null && sector == _selectedSetorEstoque,
      orElse: () => null,
    );

    if (matchingSector != null) {
      _selectedSetorEstoque = matchingSector;
      return matchingSector;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _selectedSetorEstoque = null;
          });
        }
      });
      return null;
    }
  }

  List<ExpeditionSituation> _getFilteredSituations() {
    return ExpeditionSituation.values.where((situacao) {
      return situacao != ExpeditionSituation.emPausa &&
          situacao != ExpeditionSituation.emPausa &&
          situacao != ExpeditionSituation.cancelada &&
          situacao != ExpeditionSituation.separado &&
          situacao != ExpeditionSituation.agrupado;
    }).toList();
  }
}

class _MultiSelectSituacoesDialog extends StatefulWidget {
  final List<ExpeditionSituation> situacoes;
  final List<String> selectedSituacoes;

  const _MultiSelectSituacoesDialog({required this.situacoes, required this.selectedSituacoes});

  @override
  State<_MultiSelectSituacoesDialog> createState() => _MultiSelectSituacoesDialogState();
}

class _MultiSelectSituacoesDialogState extends State<_MultiSelectSituacoesDialog> {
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
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        ElevatedButton(onPressed: () => Navigator.of(context).pop(_tempSelected), child: const Text('Aplicar')),
      ],
    );
  }
}
