import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'dart:async' show Timer;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';
import 'package:data7_expedicao/presentation/viewmodels/card_picking_viewmodel.dart';

class QuantitySelectorCard extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final CardPickingViewModel? viewModel;

  const QuantitySelectorCard({
    super.key,
    required this.controller,
    required this.focusNode,
    this.enabled = true,
    this.viewModel,
  });

  @override
  State<QuantitySelectorCard> createState() => _QuantitySelectorCardState();
}

class _QuantitySelectorCardState extends State<QuantitySelectorCard> {
  Timer? _incrementTimer;
  Timer? _decrementTimer;
  bool _isIncrementing = false;
  bool _isDecrementing = false;
  String? _lastNextItemId;

  static const Duration _initialDelay = Duration(milliseconds: 500);

  static const Duration _repeatInterval = Duration(milliseconds: 100);

  static final _minQuantity = StockShortageQuantity.one;

  @override
  void didUpdateWidget(covariant QuantitySelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final vm = widget.viewModel;
    final newNextItemId = vm?.nextItem?.item;
    if (newNextItemId != _lastNextItemId) {
      _lastNextItemId = newNextItemId;
      if (!mounted) return;
      if (vm != null && widget.controller.text.isNotEmpty) {
        final max = vm.maxQuantityForNextItem;
        if (_currentQuantity.compareTo(max) <= 0) return;
        widget.controller.text = max.display;
        widget.controller.selection = TextSelection.fromPosition(TextPosition(offset: widget.controller.text.length));
      }
    }
  }

  @override
  void dispose() {
    _incrementTimer?.cancel();
    _decrementTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.enabled ? AppColors.warning.withValues(alpha: 0.3) : colorScheme.outline.withValues(alpha: 0.3),
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(theme),
          const SizedBox(height: 6),
          _buildQuantityRow(theme, colorScheme),
          const SizedBox(height: 6),
          _buildHelpText(theme, colorScheme),
        ],
      ),
    );
  }

  StockShortageQuantity get _maxQuantity => widget.viewModel?.maxQuantityForNextItem ?? StockShortageQuantity.maximum;
  StockShortageQuantity get _currentQuantity {
    try {
      return StockShortageQuantity.parse(widget.controller.text, localized: true);
    } on StockShortageQuantityFailure {
      return _minQuantity;
    }
  }

  void _incrementOnce() {
    if (!mounted) return;
    final current = _currentQuantity;
    final max = _maxQuantity;
    if (current.compareTo(max) < 0) {
      widget.controller.text = max.remainingAfter(current).compareTo(_minQuantity) <= 0
          ? max.display
          : (current + _minQuantity).display;
    }
  }

  void _decrementOnce() {
    if (!mounted) return;
    final current = _currentQuantity;
    if (current.compareTo(_minQuantity) > 0) {
      widget.controller.text = current.remainingAfter(_minQuantity).display;
    }
  }

  void _startIncrementing() {
    if (!widget.enabled || _isIncrementing) return;

    _isIncrementing = true;
    _incrementTimer = Timer(_initialDelay, () {
      if (!mounted) {
        _stopIncrementing();
        return;
      }
      if (_isIncrementing) {
        _incrementTimer = Timer.periodic(_repeatInterval, (_) {
          if (!mounted) {
            _stopIncrementing();
            return;
          }
          if (_isIncrementing && _currentQuantity.compareTo(_maxQuantity) < 0) {
            _incrementOnce();
          } else {
            _stopIncrementing();
          }
        });
      }
    });
  }

  void _stopIncrementing() {
    _isIncrementing = false;
    _incrementTimer?.cancel();
    _incrementTimer = null;
  }

  void _startDecrementing() {
    if (!widget.enabled || _isDecrementing) return;

    _isDecrementing = true;
    _decrementTimer = Timer(_initialDelay, () {
      if (!mounted) {
        _stopDecrementing();
        return;
      }
      if (_isDecrementing) {
        _decrementTimer = Timer.periodic(_repeatInterval, (_) {
          if (!mounted) {
            _stopDecrementing();
            return;
          }
          if (_isDecrementing && _currentQuantity.compareTo(_minQuantity) > 0) {
            _decrementOnce();
          } else {
            _stopDecrementing();
          }
        });
      }
    });
  }

  void _stopDecrementing() {
    _isDecrementing = false;
    _decrementTimer?.cancel();
    _decrementTimer = null;
  }

  Widget _buildHeader(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(Icons.inventory_2, color: widget.enabled ? AppColors.warning : colorScheme.onSurfaceVariant, size: 20),
        const SizedBox(width: 6),
        Text(
          'Quantidade a Separar',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: widget.enabled ? AppColors.warning : colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildQuantityRow(ThemeData theme, ColorScheme colorScheme) {
    return Row(
      children: [
        _buildDecrementButton(),
        const SizedBox(width: 8),
        _buildQuantityField(colorScheme),
        const SizedBox(width: 8),
        _buildIncrementButton(),
      ],
    );
  }

  Widget _buildDecrementButton() {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onLongPressStart: widget.enabled ? (_) => _startDecrementing() : null,
      onLongPressEnd: widget.enabled ? (_) => _stopDecrementing() : null,
      onLongPressCancel: widget.enabled ? _stopDecrementing : null,
      child: Container(
        decoration: BoxDecoration(
          color: widget.enabled ? AppColors.warning.withValues(alpha: 0.1) : colorScheme.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        child: Semantics(
          label: 'Diminuir quantidade',
          child: IconButton(
            onPressed: widget.enabled ? _decrementOnce : null,
            icon: Icon(Icons.remove, color: widget.enabled ? AppColors.warning : colorScheme.onSurfaceVariant),
            style: IconButton.styleFrom(backgroundColor: AppColors.transparent, shape: const CircleBorder()),
          ),
        ),
      ),
    );
  }

  Widget _buildIncrementButton() {
    return GestureDetector(
      onLongPressStart: widget.enabled ? (_) => _startIncrementing() : null,
      onLongPressEnd: widget.enabled ? (_) => _stopIncrementing() : null,
      onLongPressCancel: widget.enabled ? _stopIncrementing : null,
      child: Container(
        decoration: BoxDecoration(
          color: widget.enabled ? AppColors.warning.withValues(alpha: 0.1) : AppColors.grey.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Semantics(
          label: 'Aumentar quantidade',
          child: IconButton(
            onPressed: widget.enabled ? _incrementOnce : null,
            icon: Icon(Icons.add, color: widget.enabled ? AppColors.warning : AppColors.grey),
            style: IconButton.styleFrom(backgroundColor: AppColors.transparent, shape: const CircleBorder()),
          ),
        ),
      ),
    );
  }

  Widget _buildQuantityField(ColorScheme colorScheme) {
    final currentQuantity = _currentQuantity;
    final maxQuantity = _maxQuantity;
    final exceedsMax = currentQuantity.compareTo(maxQuantity) > 0;
    final borderColor = exceedsMax ? AppColors.error : (widget.enabled ? AppColors.warning : colorScheme.outline);

    return Expanded(
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        enabled: widget.enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        inputFormatters: [
          TextInputFormatter.withFunction(
            (oldValue, newValue) => RegExp(r'^\d{0,14}([,.]\d{0,4})?$').hasMatch(newValue.text) ? newValue : oldValue,
          ),
        ],
        onChanged: (value) {
          if (value.isEmpty) {
            widget.controller.text = _minQuantity.display;
            widget.controller.selection = TextSelection.fromPosition(
              TextPosition(offset: widget.controller.text.length),
            );
            return;
          }
          if (_currentQuantity.compareTo(_maxQuantity) > 0) {
            widget.controller.text = _maxQuantity.display;
            widget.controller.selection = TextSelection.fromPosition(
              TextPosition(offset: widget.controller.text.length),
            );
            _showMaxQuantityExceededFeedback();
          }
        },
        decoration: InputDecoration(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: borderColor, width: 2),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: colorScheme.outline),
          ),
          errorText: exceedsMax ? 'Máximo: ${maxQuantity.display}' : null,
          errorMaxLines: 1,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          fillColor: widget.enabled ? null : colorScheme.surfaceContainerHighest,
          filled: !widget.enabled,
        ),
        style: AppFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: exceedsMax ? AppColors.error : (widget.enabled ? null : colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }

  void _showMaxQuantityExceededFeedback() {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
  }

  Widget _buildHelpText(ThemeData theme, ColorScheme colorScheme) {
    final maxQuantity = _maxQuantity;

    final viewModel = widget.viewModel;
    final nextItem = viewModel?.nextItem;
    final remaining = nextItem == null || viewModel == null
        ? null
        : nextItem.physicalTarget.remainingAfter(viewModel.picked(nextItem.item)).wireValue.replaceAll('.', ',');

    final helpText = remaining != null
        ? 'Quantidade restante a separar: $remaining'
        : 'Defina a quantidade que será separada (máximo: ${maxQuantity.display})';

    return Text(
      helpText,
      style: theme.textTheme.bodySmall?.copyWith(
        color: widget.enabled ? colorScheme.onSurfaceVariant : colorScheme.onSurfaceVariant,
      ),
    );
  }
}
