import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/expedition_sector_stock_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_sheet.dart';
import 'package:data7_expedicao/ui/widgets/separation/situation_filter_dialog.dart';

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
    _selectedSituacoes = List.of(viewModel.situacoesFilter ?? const <String>[]);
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
    return FilterSheet(
      title: 'Filtros de Separação',
      active: context.select<SeparationViewModel, bool>((vm) => vm.hasActiveFilters),
      loading: context.select<SeparationViewModel, bool>((vm) => vm.isLoading),
      scrollAll: true,
      spacing: 24,
      canSubmit: () => !context.read<SeparationViewModel>().isLoading,
      onClear: _clearFilters,
      onApply: _applyFilters,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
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
            isExpanded: true,
            initialValue: _selectedOrigem,
            decoration: const InputDecoration(
              labelText: 'Origem',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.source),
            ),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('Todas as origens')),
              ...ExpeditionOrigem.values.map(
                (origem) => DropdownMenuItem<String>(
                  value: origem.code,
                  child: Text(origem.description, overflow: TextOverflow.ellipsis),
                ),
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
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Setor de Estoque',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.business),
                ),
                initialValue: _getValidSelectedSector(viewModel),
                items: [
                  const DropdownMenuItem<ExpeditionSectorStockModel?>(value: null, child: Text('Todos os setores')),
                  ...viewModel.availableSectors.map((setor) {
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
        ],
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked =
        await showDatePicker(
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

    if (mounted && picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  void _clearFilters() {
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
  }

  void _applyFilters() {
    final viewModel = context.read<SeparationViewModel>();

    viewModel.setCodSepararEstoqueFilter(_codSepararEstoqueController.text);
    viewModel.setOrigemFilter(_selectedOrigem);
    viewModel.setCodOrigemFilter(_codOrigemController.text);
    viewModel.setSituacoesFilter(_selectedSituacoes.isEmpty ? null : _selectedSituacoes);
    viewModel.setDataEmissaoFilter(_selectedDate);
    viewModel.setSetorEstoqueFilter(_selectedSetorEstoque);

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

    final result =
        await DialogRoutes.show<List<String>>(
          context: context,
          builder: (dialogContext) =>
              SituationFilterDialog(situacoes: situacoes, selectedSituacoes: _selectedSituacoes),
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
