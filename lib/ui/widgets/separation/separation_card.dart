import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/custom_simple_button.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_text_styles.dart';
import 'package:data7_expedicao/core/theme/theme_extensions.dart';

class SeparationCard extends StatelessWidget {
  final SeparateConsultationModel separation;
  final VoidCallback? onTap;
  final VoidCallback? onSeparate;
  final VoidCallback? onPrint;
  final bool isPrinting;
  final bool blocked;
  final bool readOnly;
  final VoidCallback? retryLock;

  const SeparationCard({
    super.key,
    required this.separation,
    this.onTap,
    this.onSeparate,
    this.onPrint,
    this.isPrinting = false,
    this.blocked = false,
    this.readOnly = false,
    this.retryLock,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.1), width: 1),
      ),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Código',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${separation.codSepararEstoque}',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.adaptivePrimary(colorScheme),
                            ),
                          ),
                        ],
                      ),
                    ),

                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: separation.situacao.color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        separation.situacao.description,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                _buildInfoRow(
                  context,
                  icon: Icons.business,
                  label: 'Entidade',
                  value: separation.nomeEntidade,
                  subtitle: separation.tipoEntidade.description,
                ),

                const SizedBox(height: 16),

                _buildInfoRow(
                  context,
                  icon: Icons.category,
                  label: 'Operação',
                  value: separation.nomeTipoOperacaoExpedicao,
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: _buildInfoRow(
                        context,
                        icon: Icons.priority_high,
                        label: 'Prioridade',
                        value: separation.nomePrioridade,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: _buildSetoresInfoRow(context)),
                  ],
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: _buildInfoRow(
                        context,
                        icon: Icons.calendar_today,
                        label: 'Data',
                        value: _formatDate(separation.dataEmissao),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: _buildInfoRow(
                        context,
                        icon: Icons.access_time,
                        label: 'Hora',
                        value: separation.horaEmissao,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildPrintButton(context),
                  ],
                ),

                if (separation.observacao != null && separation.observacao!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildInfoRow(
                    context,
                    icon: Icons.note,
                    label: 'Observação',
                    value: separation.observacao!,
                    maxLines: 2,
                  ),
                ],

                const SizedBox(height: 20),

                _buildSeparateButton(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    String? subtitle,
    int? maxLines,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                maxLines: maxLines,
                overflow: maxLines != null ? TextOverflow.ellipsis : null,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSetoresInfoRow(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final setoresText = '[${separation.codSetoresEstoque.join(', ')}]';
    final setoresColor = theme.adaptivePrimary(colorScheme);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.business_center, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Setores',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                setoresText,
                style: AppTextStyles.code(
                  context,
                  color: setoresColor,
                ).copyWith(fontSize: theme.textTheme.bodyMedium?.fontSize, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSeparateButton(BuildContext context) {
    if (blocked) {
      return CustomSimpleButtonVariations.primary(
        text: readOnly
            ? 'Sem edição · Consultar novamente'
            : retryLock == null
            ? 'Aguardando liberação do ERP'
            : 'Consultar novamente',
        icon: Icons.lock_clock,
        onPressed: retryLock,
      );
    }
    return Semantics(
      button: true,
      label: 'Abrir Separação',
      hint: 'Abre esta separação para separar itens',
      child: CustomSimpleButtonVariations.primary(
        text: 'Abrir Separação',
        icon: Icons.inventory_2,
        onPressed: () => _onSeparatePressed(context),
      ),
    );
  }

  Widget _buildPrintButton(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final actionColor = theme.adaptivePrimary(colorScheme);

    if (isPrinting) {
      return SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(actionColor)),
          ),
        ),
      );
    }

    return Tooltip(
      message: 'Imprimir lista',
      child: SizedBox(
        width: 40,
        height: 40,
        child: IconButton(
          onPressed: onPrint,
          icon: const Icon(Icons.print_outlined, size: 20),
          style: IconButton.styleFrom(
            foregroundColor: actionColor,
            side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.35)),
            backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: theme.isDark ? 0.35 : 1),
            disabledForegroundColor: colorScheme.onSurface.withValues(alpha: 0.38),
          ),
        ),
      ),
    );
  }

  void _onSeparatePressed(BuildContext context) {
    if (onSeparate != null) {
      onSeparate!();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Separação ${separation.codSepararEstoque} - Funcionalidade em desenvolvimento'),
          duration: const Duration(seconds: 2),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}
