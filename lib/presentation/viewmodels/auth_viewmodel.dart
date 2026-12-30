import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/operator_access.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/usecases/user/login_user_usecase.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error, needsUserSelection }

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required LoginUserUseCase loginUserUseCase,
    this.queueChanges,
    this.access,
    this.hasCredential,
    IUserSessionService? userSessionService,
    UserSystemRepository? userSystemRepository,
  }) : _loginUserUseCase = loginUserUseCase,
       _userSessionService = userSessionService ?? locator<IUserSessionService>(),
       _userSystemRepository = userSystemRepository ?? locator<UserSystemRepository>() {
    queueChanges?.addListener(_ticketChanged);
  }

  final OperatorAccess? access;
  final ValueListenable<int>? queueChanges;
  final bool Function(AppUser)? hasCredential;
  int get queueGeneration => queueChanges?.value ?? SessionGeneration.current;
  int _refresh = 0;
  int _connection = 0;
  int get connectionRevision => _connection;
  int? _authenticatedGeneration;
  bool _online = true;
  bool _confirmed = true;
  bool _disposed = false;

  bool get queueReady {
    final user = _currentUser;
    return isAuthenticated &&
        _online &&
        _confirmed &&
        user != null &&
        user.matchesProfile(user.userSystemModel) &&
        (user.userSystemModel?.codSetorEstoque ?? 0) > 0 &&
        hasCredential?.call(user) == true;
  }

  void _authenticated(AppUser user, {bool refreshed = true}) {
    if (hasCredential?.call(user) != true) throw StateError('Entre novamente para confirmar o operador.');
    _currentUser = user;
    _username = user.nome;
    _status = AuthStatus.authenticated;
    _authenticatedGeneration = SessionGeneration.current;
    _confirmed = refreshed && _online;
    final profile = user.userSystemModel!;
    if (_confirmed) {
      access?.confirm(
        profile.codEmpresa!,
        user: user.codUsuario,
        login: user.codLoginApp,
        sector: profile.codSetorEstoque ?? 0,
      );
    } else {
      access?.suspend();
    }
  }

  void _ticketChanged() {
    _refresh++;
    _confirmed = false;
    access?.suspend();
    final user = _currentUser;
    if (isAuthenticated && user != null && hasCredential?.call(user) == false) {
      if (_authenticatedGeneration == SessionGeneration.current) {
        unawaited(logout());
        return;
      }
      // Uma nova tentativa já substituiu a anterior. Preserve a nova credencial.
      _clearInMemorySession();
      _status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<AppUser> _confirmedProfile(AppUser user, {required bool signed}) async {
    final code = user.codUsuario;
    final company = user.userSystemModel?.codEmpresa;
    if (code == null || code <= 0 || (user.userSystemModel != null && (company ?? 0) <= 0)) {
      throw StateError('Perfil do operador incompleto.');
    }
    final profile = await _userSystemRepository.getUserById(code, codEmpresa: company, refreshQueue: signed);
    if (!user.matchesProfile(profile)) {
      throw UserApiException('Confira o vínculo do operador e a empresa no ERP.', statusCode: 403);
    }
    return user.copyWith(userSystemModel: profile);
  }

  Future<void> queueConnectionChanged(bool connected) async {
    final request = ++_refresh;
    _connection++;
    _online = connected;
    _confirmed = false;
    access?.suspend();
    notifyListeners();
    final user = _currentUser;
    if (!connected || !isAuthenticated || user == null) return;
    final generation = SessionGeneration.current;
    if (hasCredential?.call(user) != true) {
      await logout();
      return;
    }
    bool current() =>
        !_disposed &&
        request == _refresh &&
        generation == SessionGeneration.current &&
        !SessionGeneration.changingServer &&
        identical(user, _currentUser) &&
        isAuthenticated;
    try {
      final updated = await _confirmedProfile(user, signed: true);
      if (!current()) return;
      await _userSessionService.updateUserSession(updated);
      if (!current()) return;
      _authenticated(updated);
      notifyListeners();
    } catch (error, stack) {
      if (!current()) return;
      AppLogger.warning(
        'Falha ao confirmar operador da empresa',
        tag: 'AuthViewModel',
        error: error,
        stackTrace: stack,
      );
      await logout();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    queueChanges?.removeListener(_ticketChanged);
    super.dispose();
  }

  AuthStatus _status = AuthStatus.initial;
  String _errorMessage = '';
  String _username = '';
  bool _isLoginLoading = false;
  AppUser? _currentUser;
  final LoginUserUseCase _loginUserUseCase;
  final IUserSessionService _userSessionService;
  final UserSystemRepository _userSystemRepository;

  AuthStatus get status => _status;
  String get errorMessage => _errorMessage;
  String get username => _username;
  AppUser? get currentUser => _currentUser;
  bool get isLoading => _status == AuthStatus.loading;
  bool get isLoginLoading => _isLoginLoading;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get needsUserSelection => _status == AuthStatus.needsUserSelection;

  Future<bool> confirmQRCodeLogin(
    AppUser expected,
    int generation,
    bool Function() visible, {
    required int connection,
  }) async {
    final request = _refresh;
    bool current() => !_disposed && generation == SessionGeneration.current && !SessionGeneration.changingServer;
    if (!current()) return false;
    try {
      final saved = await _userSessionService.loadUserSession();
      if (!current()) return false;
      if (visible() &&
          saved != null &&
          saved.isActive &&
          expected.codLoginApp > 0 &&
          (expected.codUsuario ?? 0) > 0 &&
          (expected.userSystemModel?.codEmpresa ?? 0) > 0 &&
          saved.codLoginApp == expected.codLoginApp &&
          saved.codUsuario == expected.codUsuario &&
          saved.userSystemModel?.codEmpresa == expected.userSystemModel?.codEmpresa &&
          saved.userSystemModel?.codUsuario == expected.codUsuario &&
          saved.userSystemModel?.codLoginApp == expected.codLoginApp &&
          saved.userSystemModel?.ativo == Situation.ativo &&
          mapEquals(saved.userSystemModel?.toMap(), expected.userSystemModel?.toMap()) &&
          hasCredential?.call(saved) == true) {
        var user = saved;
        if (connection != _connection && _online && request == _refresh) {
          user = await _confirmedProfile(saved, signed: true);
          if (!current()) return false;
          if (request == _refresh && visible()) await _userSessionService.updateUserSession(user);
        }
        if (!current()) return false;
        if (request != _refresh || !_online || !visible()) throw StateError('Conexão alterada durante o login.');
        _authenticated(user);
        _errorMessage = '';
        notifyListeners();
        return current() && isAuthenticated && identical(user, _currentUser);
      }
    } catch (_) {
      AppLogger.warning('Falha ao confirmar a sessão do QR Code.', tag: 'AuthViewModel');
    }
    if (current()) await logout();
    return false;
  }

  Future<void> checkAuthStatus() async {
    if (const bool.fromEnvironment('INTEGRATION_TEST', defaultValue: false)) {
      _status = AuthStatus.loading;
      notifyListeners();
      _status = AuthStatus.authenticated;
      _username = 'E2E User';
      _currentUser = AppUser(codLoginApp: 1, ativo: Situation.ativo, nome: 'E2E User', codUsuario: 1);
      notifyListeners();
      return;
    }

    final request = ++_refresh;
    final generation = SessionGeneration.current;
    access?.suspend();
    _clearInMemorySession();
    _status = AuthStatus.loading;
    notifyListeners();
    bool current() =>
        !_disposed &&
        generation == SessionGeneration.current &&
        !SessionGeneration.changingServer &&
        _status == AuthStatus.loading &&
        !_isLoginLoading;

    try {
      final saved = await _userSessionService.loadUserSession();
      if (!current()) {
        if (!_disposed &&
            _status == AuthStatus.loading &&
            !_isLoginLoading &&
            generation != SessionGeneration.current) {
          _status = AuthStatus.unauthenticated;
          notifyListeners();
        }
        return;
      }
      if (saved == null) {
        _status = AuthStatus.unauthenticated;
      } else if (saved.codLoginApp <= 0 ||
          !saved.isActive ||
          (saved.userSystemModel != null && !saved.matchesProfile(saved.userSystemModel))) {
        await logout();
        return;
      } else if (_requiresUserSelection(saved)) {
        _currentUser = saved;
        _username = saved.nome;
        _status = AuthStatus.needsUserSelection;
      } else {
        if (hasCredential?.call(saved) != true) {
          await logout();
          return;
        }
        final updated = await _confirmedProfile(saved, signed: true);
        if (!current()) return;
        await _userSessionService.saveUserSession(updated);
        if (!current()) return;
        _authenticated(updated, refreshed: request == _refresh);
        if (request != _refresh && _online) {
          await queueConnectionChanged(true);
          return;
        }
      }
    } catch (e, s) {
      if (!current()) return;
      AppLogger.error('Falha ao verificar status de autenticacao', tag: 'AuthViewModel', error: e, stackTrace: s);
      await logout();
      return;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> login(String username, String password) async {
    // Lock anti-race contra cliques rapidos no botao de login.
    if (_isLoginLoading) {
      return;
    }

    if (username.isEmpty || password.isEmpty) {
      _setError('Por favor, preencha todos os campos');
      notifyListeners();
      return;
    }

    if (password.length < 4) {
      _setError('Senha deve ter pelo menos 4 caracteres');
      notifyListeners();
      return;
    }

    if (password.length > 20) {
      _setError('Senha deve ter no máximo 20 caracteres');
      notifyListeners();
      return;
    }

    access?.suspend();
    _clearInMemorySession();
    _isLoginLoading = true;
    _errorMessage = '';
    notifyListeners();

    LoginResponse? candidate;
    var generation = SessionGeneration.current;
    var activating = false;
    try {
      final params = LoginUserParams(nome: username, senha: password);
      final pending = _loginUserUseCase.call(params);
      generation = SessionGeneration.current;
      final loginResponse = candidate = await pending;
      SessionGeneration.check(generation);

      if (!loginResponse.isCurrent) return;
      final account = loginResponse.user;
      final select = _requiresUserSelection(account);
      // Descobre a única empresa possível. A confirmação assinada relê o par exato.
      var user = select ? account : await _confirmedProfile(account, signed: false);
      SessionGeneration.check(generation);
      if (!loginResponse.isCurrent || _disposed) return;
      activating = true;
      await loginResponse.activateSession();
      SessionGeneration.check(generation);
      final request = _refresh;
      if (!select) {
        if (hasCredential?.call(user) != true) {
          throw UserApiException(
            'Não foi possível confirmar a empresa. Use o QR Code do ERP.',
            isValidationError: true,
          );
        }
        user = await _confirmedProfile(user, signed: true);
        SessionGeneration.check(generation);
        if (hasCredential?.call(user) != true) throw StateError('Credencial alterada.');
      }
      await _userSessionService.saveUserSession(user);
      SessionGeneration.check(generation);
      if (select) {
        _currentUser = user;
        _username = user.nome;
        _status = AuthStatus.needsUserSelection;
      } else {
        _authenticated(user, refreshed: request == _refresh);
        if (request != _refresh && _online) await queueConnectionChanged(true);
      }
      activating = false;

      if (_status != AuthStatus.error) {
        _errorMessage = '';
      }
    } on UserApiException catch (e) {
      if (generation != SessionGeneration.current) return;
      if (e.statusCode == 401) {
        _setError('Credenciais invalidas');
      } else if (e.statusCode == 409) {
        _setError('Confira o cadastro do operador ou use o QR Code da empresa correta.');
      } else if (e.isValidationError) {
        _setError(e.message);
      } else {
        _setError('Erro no servidor: ${e.message}');
      }
    } catch (e) {
      if (generation != SessionGeneration.current) return;
      _setError('Não foi possível concluir o login. Tente novamente.');
    } finally {
      try {
        if (_status == AuthStatus.error && generation == SessionGeneration.current) {
          _clearInMemorySession();
          if (activating) await _userSessionService.clearUserSession();
        }
      } finally {
        await candidate?.cancelIfPending();
        _isLoginLoading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<void> logout() async {
    _refresh++;
    access?.suspend();
    _status = AuthStatus.loading;
    notifyListeners();

    _clearInMemorySession();
    final clearing = _userSessionService.clearUserSession();
    final generation = SessionGeneration.current;
    try {
      await clearing;
    } catch (e, s) {
      AppLogger.error('Falha ao limpar sessao no logout', tag: 'AuthViewModel', error: e, stackTrace: s);
    }

    if (generation != SessionGeneration.current) return;

    _username = '';
    _currentUser = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = '';
    if (!_disposed) notifyListeners();
  }

  void clearError() {
    _errorMessage = '';
    if (_status == AuthStatus.error) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    }
  }

  Future<void> updateUserAfterSelection(AppUser updatedUser) async {
    final generation = SessionGeneration.current;
    final previous = _currentUser;
    if (previous == null ||
        previous.codLoginApp != updatedUser.codLoginApp ||
        (previous.codUsuario != null && previous.codUsuario != updatedUser.codUsuario)) {
      throw StateError('O operador mudou durante a atualização.');
    }

    final company = updatedUser.userSystemModel?.codEmpresa;
    if (previous.codUsuario != null && previous.userSystemModel?.codEmpresa != company) {
      throw StateError('Use o QR Code da empresa para mudar de perfil.');
    }
    final request = ++_refresh;
    access?.suspend();
    _confirmed = false;
    try {
      if (!updatedUser.isActive ||
          (company ?? 0) <= 0 ||
          updatedUser.userSystemModel?.codUsuario != updatedUser.codUsuario) {
        throw StateError('Perfil incompleto.');
      }
      if (hasCredential?.call(updatedUser) != true) {
        await logout();
        return;
      }
      final updated = await _confirmedProfile(updatedUser, signed: true);
      SessionGeneration.check(generation);
      if (!identical(previous, _currentUser) || request != _refresh) throw StateError('Sessão alterada.');
      await _userSessionService.saveUserSession(updated);
      SessionGeneration.check(generation);
      if (!identical(previous, _currentUser) || request != _refresh) throw StateError('Sessão alterada.');
      _authenticated(updated);
      notifyListeners();
    } catch (_) {
      if (generation == SessionGeneration.current && identical(previous, _currentUser)) await logout();
      throw StateError('Não foi possível confirmar o operador atualizado.');
    }
  }

  Future<void> cancelUserSelection() => logout();

  bool _requiresUserSelection(AppUser user) => user.codUsuario == null;

  void _setError(String message) {
    _errorMessage = message;
    _status = AuthStatus.error;
  }

  void _clearInMemorySession() {
    _username = '';
    _currentUser = null;
  }
}
