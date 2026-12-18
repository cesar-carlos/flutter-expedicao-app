import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';

/// Retira o scanner e os controles do documento cancelado sem fechar
/// diálogos do sistema ou alterar a pilha de navegação.
class SeparationAccess extends StatefulWidget {
  final ActiveSeparations active;
  final int company;
  final int document;
  final Widget child;
  const SeparationAccess({
    super.key,
    required this.active,
    required this.company,
    required this.document,
    required this.child,
  });

  @override
  State<SeparationAccess> createState() => _SeparationAccessState();
}

class _SeparationAccessState extends State<SeparationAccess> {
  late final int _identity;
  final _ended = ValueNotifier(false);
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _identity = widget.active.identity;
    _watch();
  }

  void _watch() {
    widget.active
      ..edit(this, widget.company, widget.document)
      ..observe(this, _changed);
  }

  @override
  void didUpdateWidget(SeparationAccess oldWidget) {
    super.didUpdateWidget(oldWidget);
    oldWidget.active.remove(this);
    if (_identity == widget.active.identity) _watch();
  }

  void _changed() {
    if (_identity != widget.active.identity || widget.active.cancelled(widget.company, widget.document)) {
      _ended.value = true;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.active.remove(this);
    _ended.dispose();
    super.dispose();
  }

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.active.revalidate?.call(widget.company, widget.document);
    } catch (error, stack) {
      AppLogger.warning('Falha ao revalidar a separação', tag: 'SeparationAccess', error: error, stackTrace: stack);
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_identity != widget.active.identity) {
      return Scaffold(
        appBar: AppBar(title: const Text('Sessão alterada')),
        body: const Center(child: Text('Volte à lista e consulte a separação novamente.')),
      );
    }
    final cancelled = widget.active.cancelled(widget.company, widget.document);
    final blocked = widget.active.blocked(widget.company, widget.document);
    return Stack(
      children: [
        if (!cancelled)
          ExcludeFocus(
            excluding: blocked,
            child: Offstage(
              offstage: blocked,
              child: DocumentDialogs(ended: _ended, child: widget.child),
            ),
          ),
        if (blocked)
          Scaffold(
            appBar: AppBar(title: Text('Separação ${widget.document}')),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cancelled
                        ? 'Separação cancelada pelo ERP. Volte à lista.'
                        : _failed
                        ? 'Falha na consulta. Confira a conexão.'
                        : 'Aguardando validação da separação.',
                    textAlign: TextAlign.center,
                  ),
                  if (!cancelled)
                    TextButton(onPressed: _busy ? null : _retry, child: const Text('Consultar novamente')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
