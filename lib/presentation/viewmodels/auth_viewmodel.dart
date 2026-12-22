import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:flutter/foundation.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/usecases/user/login_user_usecase.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error, needsUserSelection }

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required LoginUserUseCase loginUserUseCase,
    this.queueChanges,
    this.hasCredential,
    this.invalidateCredential,
    IUserSessionService? userSessionService,
    UserSystemRepository? userSystemRepository,
  }) : _loginUserUseCase = loginUserUseCase,
       _userSessionService = userSessionService ?? locator<IUserSessionService>(),
       _userSystemRepository = userSystemRepository ?? locator<UserSystemRepository>() {
    queueChanges?.addListener(_ticketChanged);
  }

  final ValueListenable<int>? queueChanges;
  final bool Function(AppUser)? hasCredential;
  final Future<void> Function()? invalidateCredential;
  int get queueGeneration => queueChanges?.value ?? SessionGeneration.current;
  int _refresh = 0;
  bool _online = true;
  bool _confirmed = true;
  bool _disposed = false;

  bool get queueReady {
    final user = _currentUser;
    return isAuthenticated &&
        _online &&
        _confirmed &&
        user != null &&
        user.isActive &&
        user.userSystemModel?.ativo == Situation.ativo &&
        user.userSystemModel?.codUsuario == user.codUsuario &&
        (user.userSystemModel?.codEmpresa ?? 0) > 0 &&
        hasCredential?.call(user) == true;
  }

  Future<void> _authenticated() async {
    _status = AuthStatus.authenticated;
    // The socket may have reconnected while login or QR confirmation was awaiting storage.
    if (_online && !_confirmed) await queueConnectionChanged(true);
  }

  void _ticketChanged() {
    _refresh++;
    _confirmed = true;
    notifyListeners();
  }

  Future<void> queueConnectionChanged(bool connected) async {
    final request = ++_refresh;
    _online = connected;
    _confirmed = false;
    notifyListeners();
    final user = _currentUser;
    final company = user?.userSystemModel?.codEmpresa;
    final code = user?.codUsuario;
    if (!connected ||
        !isAuthenticated ||
        user == null ||
        company == null ||
        company <= 0 ||
        code == null ||
        hasCredential?.call(user) != true) {
      return;
    }
    final generation = SessionGeneration.current;
    bool current() =>
        !_disposed &&
        request == _refresh &&
        generation == SessionGeneration.current &&
        identical(user, _currentUser) &&
        isAuthenticated &&
        hasCredential?.call(user) == true;
    try {
      final model = await _userSystemRepository.getUserById(code, codEmpresa: company, refreshQueue: true);
      if (!current()) return;
      if (model == null ||
          model.ativo != Situation.ativo ||
          model.codEmpresa != company ||
          model.codUsuario != code ||
          model.codLoginApp != user.codLoginApp) {
        await invalidateCredential?.call();
        return;
      }
      final updated = user.copyWith(userSystemModel: model);
      await _userSessionService.updateUserSession(updated);
      if (!current()) return;
      _currentUser = updated;
      _confirmed = true;
      notifyListeners();
    } catch (error, stack) {
      if (!current()) return;
      if (error is UserApiException && const {401, 403, 409}.contains(error.statusCode)) {
        await invalidateCredential?.call();
      }
      AppLogger.warning('Falha ao confirmar operador da fila', tag: 'AuthViewModel', error: error, stackTrace: stack);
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

  Future<bool> confirmQRCodeLogin(AppUser expected, int generation, bool Function() visible) async {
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
          (hasCredential?.call(saved) ?? true)) {
        _currentUser = saved;
        _username = saved.nome;
        _errorMessage = '';
        _status = AuthStatus.authenticated;
        _confirmed = true;
        notifyListeners();
        return current() && isAuthenticated && identical(saved, _currentUser);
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

    _status = AuthStatus.loading;
    notifyListeners();

    try {
      final generation = SessionGeneration.current;
      final savedUser = await _userSessionService.loadUserSession();
      if (SessionGeneration.current != generation || SessionGeneration.changingServer) {
        if (_status == AuthStatus.loading && !_isLoginLoading) {
          _clearInMemorySession();
          _status = AuthStatus.unauthenticated;
          notifyListeners();
        }
        return;
      }

      if (savedUser == null) {
        _clearInMemorySession();
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return;
      }

      _currentUser = savedUser;
      _username = savedUser.nome;

      if (savedUser.codLoginApp <= 0 || savedUser.ativo != Situation.ativo) {
        await logout();
        return;
      }
      if (_requiresUserSelection(savedUser)) {
        _status = AuthStatus.needsUserSelection;
      } else {
        final loaded = await _loadAndAttachUserSystemModel(allowOffline: _hasCompleteSession(savedUser));
        if (generation != SessionGeneration.current) return;
        if (loaded) {
          await _authenticated();
        } else {
          await logout();
          return;
        }
      }
    } catch (e, s) {
      AppLogger.error('Falha ao verificar status de autenticacao', tag: 'AuthViewModel', error: e, stackTrace: s);
      _clearInMemorySession();
      _status = AuthStatus.unauthenticated;
    }

    notifyListeners();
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
      _username = loginResponse.user.nome;
      _currentUser = loginResponse.user;

      final select = _requiresUserSelection(loginResponse.user);
      if (!select) {
        final loaded = await _loadAndAttachUserSystemModel(isCurrent: () => loginResponse.isCurrent);
        if (!loginResponse.isCurrent || generation != SessionGeneration.current) return;
        if (!loaded) {
          _clearInMemorySession();
          _setError('Nao foi possivel carregar os dados do usuario no sistema. Tente novamente.');
          return;
        }
      }

      activating = true;
      await loginResponse.activateSession();
      SessionGeneration.check(generation);
      await _userSessionService.saveUserSession(_currentUser!);
      SessionGeneration.check(generation);
      if (select) {
        _status = AuthStatus.needsUserSelection;
      } else {
        await _authenticated();
      }
      activating = false;

      if (_status != AuthStatus.error) {
        _errorMessage = '';
      }
    } on UserApiException catch (e) {
      if (generation != SessionGeneration.current) return;
      if (e.statusCode == 401) {
        _setError('Credenciais invalidas');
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
    notifyListeners();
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

    try {
      await _userSessionService.saveUserSession(updatedUser);
    } catch (_) {
      if (generation == SessionGeneration.current) await logout();
      rethrow;
    }
    SessionGeneration.check(generation);
    _currentUser = updatedUser;
    final valid = updatedUser.ativo == Situation.ativo && await _loadAndAttachUserSystemModel();
    SessionGeneration.check(generation);
    if (!valid) {
      await logout();
      throw StateError('Nao foi possivel confirmar o operador atualizado.');
    }
    await _authenticated();
    notifyListeners();
  }

  Future<void> cancelUserSelection() => logout();

  Future<bool> _loadAndAttachUserSystemModel({bool Function()? isCurrent, bool allowOffline = false}) async {
    if (_currentUser?.codUsuario == null) {
      return false;
    }

    try {
      final generation = SessionGeneration.current;
      final original = _currentUser!;
      final UserSystemModel? userSystemModel;
      try {
        userSystemModel = await _userSystemRepository.getUserById(
          original.codUsuario!,
          codEmpresa: original.userSystemModel?.codEmpresa,
        );
      } on UserApiException catch (error) {
        if (error.statusCode == 409 && isCurrent != null) rethrow;
        if (!allowOffline ||
            error.code == 'INVALID_RESPONSE' ||
            (error.statusCode != null && !const {408, 502, 503, 504}.contains(error.statusCode))) {
          rethrow;
        }
        return generation == SessionGeneration.current &&
            identical(original, _currentUser) &&
            original.userSystemModel?.ativo == Situation.ativo &&
            original.userSystemModel?.codUsuario == original.codUsuario &&
            original.userSystemModel?.codLoginApp == original.codLoginApp;
      }
      if (generation != SessionGeneration.current || !identical(_currentUser, original)) return false;

      if (isCurrent != null && !isCurrent()) return false;
      if (userSystemModel == null) {
        AppLogger.warning(
          'UserSystemModel nao encontrado para codUsuario=${_currentUser!.codUsuario}',
          tag: 'AuthViewModel',
        );
        return false;
      }

      if ((original.userSystemModel?.codEmpresa != null &&
              original.userSystemModel?.codEmpresa != userSystemModel.codEmpresa) ||
          userSystemModel.codLoginApp != original.codLoginApp ||
          userSystemModel.codUsuario != original.codUsuario ||
          userSystemModel.ativo != Situation.ativo) {
        return false;
      }
      final updated = original.copyWith(userSystemModel: userSystemModel);
      // No login manual a sessão só é gravada após ativar a credencial.
      if (isCurrent == null) await _userSessionService.saveUserSession(updated);
      if (generation != SessionGeneration.current || !identical(_currentUser, original)) return false;
      _currentUser = updated;
      return true;
    } catch (e, s) {
      if (e is UserApiException && e.statusCode == 409 && isCurrent != null) {
        throw UserApiException(
          'Confira o cadastro do operador ou use o QR da empresa correta.',
          statusCode: 409,
          isValidationError: true,
        );
      }
      AppLogger.error('Erro ao carregar UserSystemModel', tag: 'AuthViewModel', error: e, stackTrace: s);
      return false;
    }
  }

  bool _requiresUserSelection(AppUser user) => user.codUsuario == null;

  bool _hasCompleteSession(AppUser user) => user.codUsuario != null && user.userSystemModel != null;

  void _setError(String message) {
    _errorMessage = message;
    _status = AuthStatus.error;
  }

  void _clearInMemorySession() {
    _username = '';
    _currentUser = null;
  }
}
