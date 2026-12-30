import 'dart:async';
import 'package:data7_expedicao/domain/services/separation_cancellation_lock.dart';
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
  final int? cart;
  final Widget child;
  const SeparationAccess({
    super.key,
    required this.active,
    required this.company,
    required this.document,
    this.cart,
    required this.child,
  });

  @override
  State<SeparationAccess> createState() => _SeparationAccessState();
}

class _SeparationAccessState extends State<SeparationAccess> with WidgetsBindingObserver {
  late final int _identity;
  final _ended = ValueNotifier(false);
  bool _busy = false;
  bool _failed = false;
  bool _entering = false;
  bool _opened = false;

  void _enter() {
    final lock = widget.active.lock;
    if (lock == null && widget.active.recovery == null) return;
    _entering = true;
    _opened = false;
    final company = widget.company;
    final document = widget.document;
    scheduleMicrotask(() {
      if (!mounted || _identity != widget.active.identity || company != widget.company || document != widget.document) {
        return;
      }
      // A partir daqui a fase da consulta mais recente controla a abertura.
      _entering = false;
      // A tela anterior pode ter sido fechada durante a queda, antes de
      // o monitor obter a lista de documentos abertos na reconexão.
      if (widget.active.needsDocument(company, document) && widget.active.revalidate != null) {
        unawaited(_retry());
      } else {
        if (widget.cart != null) unawaited(widget.active.recovery?.refresh((company, document), suspend: true));
        unawaited(lock?.refresh(company, document));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _identity = widget.active.identity;
    _watch();
    _enter();
  }

  void _watch() {
    widget.active
      ..edit(this, widget.company, widget.document)
      ..observe(this, _changed);
  }

  @override
  void didUpdateWidget(SeparationAccess oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company == widget.company &&
        oldWidget.document == widget.document &&
        oldWidget.cart == widget.cart &&
        identical(oldWidget.active, widget.active)) {
      return;
    }
    oldWidget.active.remove(this);
    if (_identity == widget.active.identity) {
      _watch();
      _enter();
    }
  }

  String? get _recovery =>
      widget.cart == null ? null : widget.active.recovery?.message((widget.company, widget.document), widget.cart!);

  void _changed() {
    _ended.value =
        _recovery != null ||
        _identity != widget.active.identity ||
        widget.active.blocked(widget.company, widget.document);
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        !mounted ||
        _identity != widget.active.identity ||
        widget.active.cancelled(widget.company, widget.document)) {
      return;
    }
    unawaited(widget.active.lock?.refresh(widget.company, widget.document));
    if (widget.cart != null) {
      unawaited(widget.active.recovery?.refresh((widget.company, widget.document), suspend: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.active.remove(this);
    _ended.dispose();
    super.dispose();
  }

  Future<void> _retry() async {
    if (!mounted || _busy || _identity != widget.active.identity) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final retry = widget.active.revalidate;
      if (retry != null) {
        await retry(widget.company, widget.document);
      } else {
        await widget.active.recovery?.refresh((widget.company, widget.document));
        await widget.active.lock?.refresh(widget.company, widget.document);
      }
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
    final phase = widget.active.lock?.phase(widget.company, widget.document);
    final recovery = widget.active.blocked(widget.company, widget.document) ? null : _recovery;
    final blocked = _entering || recovery != null || widget.active.blocked(widget.company, widget.document);
    if (!blocked) _opened = true;
    return Stack(
      children: [
        if (!cancelled && _opened)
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
                        : phase == CancellationPhase.readOnly
                        ? 'A situação atual da separação não permite edição. Volte à lista.'
                        : phase == CancellationPhase.locked
                        ? 'Cancelamento em andamento no ERP. Aguarde a confirmação do servidor.'
                        : _failed ||
                              phase == CancellationPhase.failed ||
                              widget.active.verificationFailed(widget.company, widget.document)
                        ? 'Falha na consulta. Confira a conexão.'
                        : recovery ?? 'Aguardando validação da separação.',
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
