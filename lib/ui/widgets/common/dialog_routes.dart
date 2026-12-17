import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Guarda a rota exata mesmo antes do primeiro quadro do diálogo.
class DialogHandle {
  DialogRoute<void>? _route;

  bool get isShowing => _route?.isActive == true;

  Future<void> show(
    BuildContext context,
    WidgetBuilder builder, {
    bool dismissible = false,
    bool notice = false,
  }) async {
    if (isShowing) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: dismissible,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (context) => PopScope(canPop: dismissible, child: builder(context)),
    );
    _route = route;
    if (notice) DialogRoutes._notices[navigator] ??= <DialogRoute<void>>{};
    if (notice) DialogRoutes._notices[navigator]!.add(route);
    try {
      await navigator.push(route);
    } finally {
      if (notice) {
        unawaited(
          route.completed.then<void>((_) {
            DialogRoutes._notices[navigator]?.remove(route);
          }),
        );
      }
      if (identical(_route, route)) _route = null;
    }
  }

  void close() {
    final route = _route;
    _route = null;
    if (route != null && route.isActive) route.navigator!.removeRoute(route);
  }

  // Durante o descarte do widget, o Navigator pode estar atualizando as rotas.
  void dispose() => scheduleMicrotask(close);
}

abstract final class DialogRoutes {
  static final _notices = Expando<Set<DialogRoute<void>>>();

  static bool current(BuildContext context) => context.mounted && ModalRoute.of(context)?.isCurrent == true;

  static bool canScan(BuildContext context) =>
      current(context) && _notices[Navigator.of(context, rootNavigator: true)]?.isNotEmpty != true;

  static bool close<T>(BuildContext context, [T? result]) {
    if (!current(context)) return false;
    Navigator.of(context).pop<T>(result);
    return true;
  }

  static Future<bool> ready(BuildContext context) async {
    if (!context.mounted) return false;
    final navigator = Navigator.of(context, rootNavigator: true);
    final notices = _notices[navigator];
    while (notices != null && notices.isNotEmpty) {
      final route = notices.last;
      await route.completed;
      notices.remove(route);
      if (!context.mounted) return false;
    }
    return current(context);
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    Listenable? changes,
    bool Function()? valid,
  }) async {
    if (!context.mounted) return null;
    final navigator = Navigator.of(context, rootNavigator: true);
    if (_notices[navigator]?.isNotEmpty == true) {
      await ready(context);
    }
    if (!context.mounted || !navigator.mounted || !current(context)) return null;
    if (valid == null) {
      return showDialog<T>(context: context, builder: builder, barrierDismissible: barrierDismissible);
    }
    if (!valid()) return null;
    final route = DialogRoute<T>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: barrierDismissible,
      builder: builder,
    );
    void check() {
      if (context.mounted && valid()) return;
      scheduleMicrotask(() {
        if (route.isActive) navigator.removeRoute(route);
      });
    }

    changes?.addListener(check);
    try {
      return await navigator.push(route);
    } finally {
      changes?.removeListener(check);
    }
  }
}
