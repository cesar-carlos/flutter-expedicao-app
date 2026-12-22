import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';

enum UserSelectionState { initial, loading, loaded, selecting, selected }

class UserSelectionViewModel extends ChangeNotifier {
  final UserSystemRepository _userSystemRepository;
  final UserRepository _userRepository;
  BuildContext? _context;
  bool _disposed = false;
  int _request = 0;
  int _generation = SessionGeneration.current;
  bool _linking = false;

  bool _current(int request) =>
      !_disposed &&
      request == _request &&
      _generation == SessionGeneration.current &&
      !SessionGeneration.changingServer;

  UserSelectionViewModel(this._userSystemRepository, this._userRepository);

  void setContext(BuildContext context) {
    _context = context;
  }

  /// Bug DDDD: BuildContext armazenado em ViewModel e anti-pattern. Como
  /// refatorar tudo seria GRANDE (quebra a API publica), no minimo
  /// validamos `mounted` antes de cada uso para evitar:
  /// - Erros "Looking up a deactivated widget's ancestor is unsafe"
  /// - Crashes ao mostrar SnackBar/dialog em widget ja removido
  /// - Memory leaks por reter referencia a tree morta.
  BuildContext? get _safeContext {
    final ctx = _context;
    if (ctx == null) return null;
    if (!ctx.mounted) {
      _context = null;
      return null;
    }
    return ctx;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  UserSelectionState _state = UserSelectionState.initial;
  List<UserSystemModel> _users = [];
  UserSystemModel? _selectedUser;
  AppUser? _currentAppUser;
  String? _errorMessage;
  String _searchQuery = '';

  bool _isLoadingMore = false;
  bool _hasMoreData = true;
  int _currentPage = 0;
  final int _pageLimit = 20;
  bool _isSearchMode = false;

  Timer? _searchTimer;
  bool _isWaitingForSearch = false;
  static const Duration _searchDebounceTime = Duration(milliseconds: 500);

  UserSelectionState get state => _state;
  List<UserSystemModel> get users => _users;
  UserSystemModel? get selectedUser => _selectedUser;
  AppUser? get currentAppUser => _currentAppUser;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  bool get confirming => _linking || _state == UserSelectionState.selected;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMoreData => _hasMoreData;
  bool get isSearchMode => _isSearchMode;
  bool get isWaitingForSearch => _isWaitingForSearch;
  int get currentPage => _currentPage;

  List<UserSystemModel> get filteredUsers {
    if (_searchQuery.isEmpty) {
      return _users;
    }
    return _users.where((user) => user.nomeUsuario.toLowerCase().contains(_searchQuery.toLowerCase())).toList();
  }

  bool isUserAvailable(UserSystemModel user) {
    return user.codLoginApp == null &&
        user.ativo == Situation.ativo &&
        user.codUsuario > 0 &&
        (user.codEmpresa ?? 0) > 0;
  }

  void initialize(AppUser appUser) {
    _generation = SessionGeneration.current;
    _currentAppUser = appUser;
    reset();
  }

  Future<void> searchUsers(String nome) async {
    if (confirming || _disposed) return;
    if (nome.trim().isEmpty) {
      _clearUsers();
      return;
    }

    _setState(UserSelectionState.loading);
    _errorMessage = null;
    _isSearchMode = true;
    _resetPagination();

    final request = ++_request;
    try {
      final pagination = Pagination.create(limit: 50, offset: 0, page: 1);
      final response = await _userSystemRepository.searchUsersByName(
        nome,
        apenasAtivos: Situation.ativo,
        pagination: pagination,
      );
      if (!_current(request)) return;

      if (response.isPartial) {
        _errorMessage = 'Lista incompleta: alguns usuários não puderam ser carregados. Atualize a busca.';
        _safeContext?.showServerError(_errorMessage!);
      }
      if (response.success && response.users.isNotEmpty) {
        _users = response.users;
        _hasMoreData = false;
        _setState(UserSelectionState.loaded);
      } else {
        _users = [];
        _setState(UserSelectionState.loaded);
        _safeContext?.showServerError(
          response.message ?? 'Nenhum usuário encontrado',
          onRetry: () => searchUsers(nome),
        );
      }
    } catch (e, s) {
      if (!_current(request)) return;
      AppLogger.warning('Erro ao buscar usuarios', tag: 'UserSelectionVM', error: e, stackTrace: s);
      _users = [];
      _errorMessage = e is UserApiException ? e.message : 'Não foi possível carregar os usuários. Tente novamente.';
      _setState(UserSelectionState.loaded);
      _safeContext?.showServerError(_errorMessage!, onRetry: () => searchUsers(nome));
    }
  }

  Future<void> loadAllUsers() async {
    if (confirming || _disposed) return;
    _setState(UserSelectionState.loading);
    _errorMessage = null;
    _isSearchMode = false;
    _resetPagination();

    final request = ++_request;
    try {
      final pagination = Pagination.create(limit: _pageLimit, offset: 0, page: 1);
      final response = await _userSystemRepository.getUsers(apenasAtivos: Situation.ativo, pagination: pagination);
      if (!_current(request)) return;

      if (response.isPartial) {
        _errorMessage = 'Lista incompleta: alguns usuários não puderam ser carregados. Atualize a busca.';
        _safeContext?.showServerError(_errorMessage!);
      }
      if (response.success) {
        _users = response.users;
        _currentPage = 1;
        _hasMoreData = response.users.length + response.invalidItemCount == _pageLimit;
        _setState(UserSelectionState.loaded);
      } else {
        _users = [];
        _setState(UserSelectionState.loaded);
        _safeContext?.showServerError(response.message ?? 'Nenhum usuário encontrado', onRetry: loadAllUsers);
      }
    } catch (e, s) {
      if (!_current(request)) return;
      AppLogger.warning('Erro ao carregar usuarios', tag: 'UserSelectionVM', error: e, stackTrace: s);
      _users = [];
      _errorMessage = e is UserApiException ? e.message : 'Não foi possível carregar os usuários. Tente novamente.';
      _setState(UserSelectionState.loaded);
      _safeContext?.showServerError(_errorMessage!, onRetry: loadAllUsers);
    }
  }

  Future<void> loadMoreUsers() async {
    if (confirming || _disposed || _isLoadingMore || !_hasMoreData || _isSearchMode) {
      return;
    }

    _isLoadingMore = true;
    _safeNotify();

    final request = ++_request;
    try {
      final pagination = Pagination.create(
        limit: _pageLimit,
        offset: _currentPage * _pageLimit,
        page: _currentPage + 1,
      );
      final response = await _userSystemRepository.getUsers(apenasAtivos: Situation.ativo, pagination: pagination);
      if (!_current(request)) return;

      if (response.isPartial) {
        _errorMessage = 'Lista incompleta: alguns usuários não puderam ser carregados. Atualize a busca.';
        _safeContext?.showServerError(_errorMessage!);
      }
      if (response.success) {
        final existing = _users.map((u) => (u.codEmpresa, u.codUsuario)).toSet();
        _users = [..._users, ...response.users.where((u) => existing.add((u.codEmpresa, u.codUsuario)))];
        _currentPage++;
        _hasMoreData = response.users.length + response.invalidItemCount == _pageLimit;
      } else {
        _hasMoreData = false;
      }
    } catch (e, s) {
      if (!_current(request)) return;
      // Bug GGGG: antes era catch silencioso. Falha em paginacao
      // virava `hasMoreData = false` sem nenhum log — usuario perdia
      // acesso ao resto da lista sem entender o motivo.
      AppLogger.warning(
        'Erro em loadMoreUsers (pagina ${_currentPage + 1})',
        tag: 'UserSelectionVM',
        error: e,
        stackTrace: s,
      );
      _hasMoreData = false;
      _errorMessage = e is UserApiException ? e.message : 'Não foi possível carregar mais usuários. Tente novamente.';
      _safeContext?.showServerError(_errorMessage!, onRetry: loadAllUsers);
    }

    if (!_current(request)) return;
    _isLoadingMore = false;
    _safeNotify();
  }

  void updateSearchQuery(String query) {
    if (confirming || _disposed || _selectedUser != null) return;
    _request++;
    _searchQuery = query;
    _searchTimer?.cancel();

    if (query.trim().isNotEmpty) {
      _isWaitingForSearch = true;
    } else {
      _isWaitingForSearch = false;
    }

    _safeNotify();
    _searchTimer = Timer(_searchDebounceTime, () {
      // Timer pode disparar 500ms apos dispose.
      if (_disposed) return;
      _performDebouncedSearch(query);
    });
  }

  void _performDebouncedSearch(String query) {
    if (_disposed) return;
    _isWaitingForSearch = false;

    if (query.trim().isEmpty) {
      _clearUsers();
    } else {
      // searchUsers trata a maioria dos erros em try/catch; este catchError
      // cobre falhas fora desse caminho (ex.: assert em notify) sem virar
      // "Unhandled Future error" no debounce do Timer.
      unawaited(
        searchUsers(query).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha não tratada em searchUsers (debounce)',
            tag: 'UserSelectionVM',
            error: e,
            stackTrace: s,
          );
        }),
      );
    }
  }

  void selectUser(UserSystemModel user) {
    if (confirming || !_current(_request)) return;
    if (!isUserAvailable(user)) {
      _safeContext?.showValidationError(
        'Usuário não disponível',
        details: 'Este usuário já está vinculado a outro dispositivo (ID: ${user.codLoginApp})',
      );
      return;
    }

    _request++;
    _searchTimer?.cancel();
    _isLoadingMore = false;
    _isWaitingForSearch = false;
    _selectedUser = user;
    _setState(UserSelectionState.loaded);
  }

  Future<bool> confirmUserSelection() async {
    if (_disposed) return false;
    if (_selectedUser == null || _currentAppUser == null) {
      _safeContext?.showValidationError(
        'Usuário ou AppUser não encontrado',
        details: 'Selecione um usuário antes de confirmar a seleção',
      );
      return false;
    }

    final account = _currentAppUser!;
    final selected = _selectedUser!;
    if (_linking ||
        !_current(_request) ||
        !isUserAvailable(selected) ||
        !account.isActive ||
        account.codUsuario != null) {
      return false;
    }
    _linking = true;
    final request = ++_request;
    _setState(UserSelectionState.selecting);
    _errorMessage = null;

    try {
      final profile = await _userSystemRepository.getUserById(selected.codUsuario, codEmpresa: selected.codEmpresa);
      if (!_current(request)) return false;
      if (profile == null ||
          !isUserAvailable(profile) ||
          profile.codEmpresa != selected.codEmpresa ||
          profile.codUsuario != selected.codUsuario) {
        throw StateError('O perfil selecionado não está mais disponível.');
      }
      final updatedAppUser = account.copyWith(codUsuario: profile.codUsuario, userSystemModel: profile);
      final result = await _userRepository.putAppUser(updatedAppUser, linkOperator: true);
      if (!_current(request)) return false;
      if (result.codLoginApp != account.codLoginApp ||
          result.codUsuario != selected.codUsuario ||
          result.ativo != Situation.ativo ||
          !identical(account, _currentAppUser) ||
          !identical(selected, _selectedUser)) {
        throw StateError('O vínculo do operador mudou durante a seleção.');
      }
      _currentAppUser = updatedAppUser.copyWith(nome: result.nome);
      _setState(UserSelectionState.selected);
      return true;
    } catch (e, s) {
      if (!_current(request)) return false;
      AppLogger.warning('Erro ao vincular usuario', tag: 'UserSelectionVM', error: e, stackTrace: s);
      _linking = false;
      _errorMessage = 'Não foi possível confirmar o vínculo. Confira a empresa e o operador no ERP.';
      _setState(UserSelectionState.loaded);
      return false;
    } finally {
      if (_current(request)) _linking = false;
    }
  }

  void _clearUsers() {
    _request++;
    _users = [];
    _setState(UserSelectionState.initial);
  }

  void clearSelection() {
    if (confirming) return;
    _searchTimer?.cancel();
    _isWaitingForSearch = false;
    _selectedUser = null;
    _searchQuery = '';
    _clearUsers();
  }

  void _setState(UserSelectionState newState) {
    _state = newState;
    _safeNotify();
  }

  void reset() {
    _linking = false;
    _request++;
    _searchTimer?.cancel();
    _isWaitingForSearch = false;
    _state = UserSelectionState.initial;
    _users = [];
    _selectedUser = null;
    _errorMessage = null;
    _searchQuery = '';
    _resetPagination();
    _safeNotify();
  }

  void _resetPagination() {
    _currentPage = 0;
    _hasMoreData = true;
    _isLoadingMore = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    _context = null;
    super.dispose();
  }
}
