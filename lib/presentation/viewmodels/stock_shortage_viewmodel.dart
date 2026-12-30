import 'package:flutter/foundation.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/stock_shortage/stock_shortage_use_case.dart';

enum StockShortageResult { applied, removed }

typedef _Identity = ({String scope, int login, int company, int user, int sector});

class StockShortageViewModel extends ChangeNotifier {
  final StockShortageUseCase useCase;
  final IUserSessionService users;
  final IAppConfigService config;
  final String? Function() session;
  final ActiveSeparations? active;
  int _revision = 0;
  StockShortageViewModel({
    this.active,
    required this.useCase,
    required this.users,
    required this.config,
    required this.session,
  });

  StockShortageContext? context;
  bool deletionVerified = false;
  StockShortageCommand? pending;
  bool busy = false;
  bool saved = false;
  bool isCorrection = false;
  String? error;
  _Identity? _loaded;
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<_Identity> _identity(StockShortageLine line) async {
    final login = await users.loadUserSession();
    final user = login?.userSystemModel;
    if (login == null ||
        login.codLoginApp <= 0 ||
        login.ativo != Situation.ativo ||
        user == null ||
        user.ativo != Situation.ativo ||
        user.codUsuario <= 0 ||
        user.codEmpresa != line.company) {
      throw const StockShortageFailure('Confira a empresa e o operador antes de informar falta.');
    }
    return (
      scope: '${config.getApiConfig().fullUrl}|${user.codUsuario}',
      login: login.codLoginApp,
      company: line.company,
      user: user.codUsuario,
      sector: user.codSetorEstoque ?? 0,
    );
  }

  void _restorePending(StockShortageCommand? command, _Identity identity, StockShortageLine line) {
    if (command != null) {
      final row = command.payload;
      if (command.loginId == null) {
        _invalidateContext();
        throw const StockShortageFailure(
          'Falta antiga sem login registrado. Confira a operação no servidor antes de prosseguir.',
        );
      }
      if (command.loginId != identity.login ||
          row['CodUsuario'] != identity.user ||
          row['CodSetorEstoqueUsuario'] != identity.sector ||
          line.fields.entries.any((entry) => row[entry.key] != entry.value)) {
        _invalidateContext();
        throw const StockShortageFailure(
          'Pendência preservada. Use o login, a empresa e o setor originais para verificar a falta.',
        );
      }
    }
    pending = command;
  }

  void _invalidateContext() {
    _loaded = null;
    context = null;
    // A pendência persistida será lida novamente no escopo do operador.
    pending = null;
  }

  void _check(bool Function()? allowed) {
    if (_disposed || allowed?.call() == false) {
      _invalidateContext();
      throw const StockShortageFailure('A separação mudou. Recarregue o contexto antes de continuar.');
    }
  }

  Future<void> load(StockShortageLine line, {required bool correction}) async {
    if (busy || _disposed) return;
    active?.watchBalance(this, (company, document) {
      if (_disposed || line.company != company || line.separation != document) return;
      _revision++;
      _invalidateContext();
      saved = false;
      error = 'O saldo mudou. Recarregue o contexto antes de continuar.';
      _notify();
    });
    final epoch = _revision;
    final edit = useCase.beginEdit?.call(line.company, line.separation);
    bool allowed() => epoch == _revision && edit?.call() != false;
    _invalidateContext();
    busy = true;
    error = null;
    saved = false;
    deletionVerified = false;
    isCorrection = correction;
    _notify();
    try {
      final identity = await _identity(line);
      _check(allowed);
      final previous = await useCase.store.read(identity.scope, line);
      _check(allowed);
      _loaded = identity;
      _restorePending(previous, identity, line);
      if (pending != null) {
        error = 'Resultado não confirmado. Verifique a operação anterior antes de fazer outro lançamento.';
        return;
      }
      var result = await useCase.repository.context(
        line,
        user: identity.user,
        sector: identity.sector,
        correction: correction,
      );
      _check(allowed);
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
        result = await useCase.repository.context(line, user: identity.user, sector: identity.sector, correction: true);
      }
      _check(allowed);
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
    if (busy || saved || _disposed) return;
    final epoch = _revision;
    final edit = useCase.beginEdit?.call(line.company, line.separation);
    bool allowed() => epoch == _revision && edit?.call() != false;
    busy = true;
    error = null;
    _notify();
    try {
      final identity = await _identity(line);
      _check(allowed);
      if (identity != _loaded) {
        _invalidateContext();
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
                  user: identity.user,
                  login: identity.login,
                  sector: identity.sector,
                  session: session() ?? '',
                  selection: selection,
                ));
      final result = await useCase(identity.scope, line, command, resolveOnly: pending != null);
      _check(allowed);
      final stored = await useCase.store.read(identity.scope, line);
      _check(allowed);
      if (await _identity(line) != identity) {
        _invalidateContext();
        throw const StockShortageFailure('Sessão alterada. Reabra a falta.');
      }
      _check(allowed);
      _restorePending(stored, identity, line);
      result.fold((row) {
        deletionVerified = row['Cancelada'] == true;
        saved = true;
      }, (failure) => error = AppFailure.forUser(failure));
      if (pending != null) error = 'Resultado não confirmado. ${error ?? ''} Verifique a operação anterior.';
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
    active?.remove(this);
    _disposed = true;
    super.dispose();
  }
}
