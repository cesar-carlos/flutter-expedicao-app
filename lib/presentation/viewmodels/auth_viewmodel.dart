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
    IUserSessionService? userSessionService,
    UserSystemRepository? userSystemRepository,
  }) : _loginUserUseCase = loginUserUseCase,
       _userSessionService = userSessionService ?? locator<IUserSessionService>(),
       _userSystemRepository = userSystemRepository ?? locator<UserSystemRepository>();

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
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return;
      }

      _currentUser = savedUser;
      _username = savedUser.nome;

      if (savedUser.ativo != Situation.ativo) {
        await logout();
        return;
      }
      if (_requiresUserSelection(savedUser)) {
        _status = AuthStatus.needsUserSelection;
      } else {
        final loaded = await _loadAndAttachUserSystemModel(allowOffline: _hasCompleteSession(savedUser));
        if (generation != SessionGeneration.current) return;
        if (loaded) {
          _status = AuthStatus.authenticated;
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
    try {
      final params = LoginUserParams(nome: username, senha: password);
      final loginResponse = candidate = await _loginUserUseCase.call(params);

      if (!loginResponse.isCurrent) return;
      _username = loginResponse.user.nome;
      _currentUser = loginResponse.user;

      if (_requiresUserSelection(loginResponse.user)) {
        await _userSessionService.saveUserSession(loginResponse.user);
        await loginResponse.activateSession();
        _status = AuthStatus.needsUserSelection;
      } else {
        final loaded = await _loadAndAttachUserSystemModel(isCurrent: () => loginResponse.isCurrent);
        if (!loginResponse.isCurrent) return;
        if (loaded) {
          await loginResponse.activateSession();
          _status = AuthStatus.authenticated;
        } else {
          _clearInMemorySession();
          _setError('Nao foi possivel carregar os dados do usuario no sistema. Tente novamente.');
        }
      }

      if (_status != AuthStatus.error) {
        _errorMessage = '';
      }
    } on UserApiException catch (e) {
      if (e.statusCode == 401) {
        _setError('Credenciais invalidas');
      } else if (e.isValidationError) {
        _setError(e.message);
      } else {
        _setError('Erro no servidor: ${e.message}');
      }
    } catch (e) {
      _setError('Erro inesperado: $e');
    } finally {
      if (_status == AuthStatus.error && candidate?.isCurrent == true) _clearInMemorySession();
      await candidate?.cancelIfPending();
      _isLoginLoading = false;
      notifyListeners();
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
    _status = AuthStatus.authenticated;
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
        userSystemModel = await _userSystemRepository.getUserById(original.codUsuario!);
      } on UserApiException catch (error) {
        if (!allowOffline ||
            error.code == 'INVALID_RESPONSE' ||
            (error.statusCode != null && !const {408, 502, 503, 504}.contains(error.statusCode))) {
          rethrow;
        }
        return generation == SessionGeneration.current &&
            identical(original, _currentUser) &&
            original.userSystemModel?.ativo == Situation.ativo &&
            original.userSystemModel?.codUsuario == original.codUsuario;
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

      if (userSystemModel.codUsuario != original.codUsuario || userSystemModel.ativo != Situation.ativo) return false;
      final updated = original.copyWith(userSystemModel: userSystemModel);
      await _userSessionService.saveUserSession(updated);
      if (generation != SessionGeneration.current || !identical(_currentUser, original)) return false;
      _currentUser = updated;
      return true;
    } catch (e, s) {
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
