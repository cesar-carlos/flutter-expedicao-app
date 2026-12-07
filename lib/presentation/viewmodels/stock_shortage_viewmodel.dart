import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';

class StockShortageViewModel extends ChangeNotifier {
  final StockShortageUseCase useCase;
  final IUserSessionService users;
  final IAppConfigService config;
  final String? Function() session;
  StockShortageViewModel({required this.useCase, required this.users, required this.config, required this.session});

  StockShortageContext? context;
  StockShortageCommand? pending;
  bool busy = false;
  bool saved = false;
  bool isCorrection = false;
  String? error;
  String? _scope;
  int _user = 0;
  int _sector = 0;
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<String> _identity() async {
    final user = (await users.loadUserSession())?.userSystemModel;
    if (user == null) throw const StockShortageFailure('Selecione o operador antes de informar falta.');
    _user = user.codUsuario;
    _sector = user.codSetorEstoque ?? 0;
    return '${config.getApiConfig().fullUrl}|$_user';
  }

  Future<void> load(StockShortageLine line, {required bool correction}) async {
    if (busy) return;
    busy = true;
    error = null;
    context = null;
    saved = false;
    isCorrection = correction;
    _notify();
    try {
      _scope = await _identity();
      pending = await useCase.store.read(_scope!, line);
      if (pending != null) {
        error = 'Resultado não confirmado. Verifique a operação anterior antes de fazer outro lançamento.';
        return;
      }
      var result = await useCase.repository.context(line, user: _user, sector: _sector, correction: correction);
      final failure = result.exceptionOrNull();
      final message = failure is AppFailure ? failure.userMessage.toLowerCase() : '';
      final existingOccurrence =
          failure is AppFailure &&
          failure.code == '50090' &&
          (message.contains('já possui ocorrência') ||
              message.contains('ja possui ocorrencia') ||
              message.contains('já tem falta') ||
              message.contains('ja tem falta'));
      if (!correction &&
          (existingOccurrence || (result.getOrNull()?.shortage.scaledValue ?? BigInt.zero) > BigInt.zero)) {
        isCorrection = true;
        result = await useCase.repository.context(line, user: _user, sector: _sector, correction: true);
      }
      result.fold((value) => context = value, (failure) => error = AppFailure.forUser(failure));
    } catch (failure) {
      error = AppFailure.forUser(failure);
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> save(
    StockShortageLine line, {
    required String input,
    required String reason,
    required Map<String, dynamic> selection,
  }) async {
    if (busy || saved) return;
    busy = true;
    error = null;
    _notify();
    try {
      if (_scope == null || await _identity() != _scope) {
        throw const StockShortageFailure('Operador ou servidor mudou. Reabra a tela no destino original.');
      }
      final current = context;
      final command =
          pending ??
          (current == null
              ? throw const StockShortageFailure('Recarregue os saldos antes de salvar.')
              : useCase.prepare(
                  context: current,
                  input: input,
                  reason: reason,
                  user: _user,
                  sector: _sector,
                  session: session() ?? '',
                  selection: selection,
                ));
      final result = await useCase(_scope!, line, command);
      pending = await useCase.store.read(_scope!, line);
      result.fold((_) => saved = true, (failure) => error = AppFailure.forUser(failure));
      if (pending != null) error = 'Resultado não confirmado. ${error ?? ''} Reenvie a mesma operação para verificar.';
      if (!saved && pending == null) context = null;
    } catch (failure) {
      error = AppFailure.forUser(failure);
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
