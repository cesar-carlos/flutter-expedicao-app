import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:data7_expedicao/data/services/queue_revocations.dart';
import 'dart:convert';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/core/network/dio_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';

class UserSessionService implements IUserSessionService {
  final Future<SharedPreferences> Function() _preferences;
  UserSessionService({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  Future<void> _writes = Future.value();
  Future<void> _serialize(Future<void> Function() action) {
    final operation = _writes.then((_) => action());
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  void Function(int?, {int? company, int? login, int? sector})? _onOperatorChanged;

  (int?, int?, int?, int)? _operator;
  int _revision = 0;

  void _notifyOperator(AppUser? user) {
    final identity = (
      user?.userSystemModel?.codUsuario,
      user?.userSystemModel?.codEmpresa,
      user?.codLoginApp,
      user?.userSystemModel?.codSetorEstoque ?? 0,
    );
    _operator = user == null ? null : identity;
    _onOperatorChanged?.call(identity.$1, company: identity.$2, login: identity.$3, sector: identity.$4);
  }

  Future<void> monitorOperator(void Function(int?, {int? company, int? login, int? sector}) listener) async {
    _onOperatorChanged = listener;
    // O perfil em disco só volta a orientar a recuperação depois de confirmado.
    final current = _operator;
    listener(current?.$1, company: current?.$2, login: current?.$3, sector: current?.$4);
  }

  static const String _appUserKey = 'current_app_user';
  static const String _isLoggedInKey = 'is_logged_in';

  @override
  Future<void> saveUserSession(AppUser appUser) {
    final generation = SessionGeneration.current;
    final revision = ++_revision;
    final next = (
      appUser.userSystemModel?.codUsuario,
      appUser.userSystemModel?.codEmpresa,
      appUser.codLoginApp,
      appUser.userSystemModel?.codSetorEstoque ?? 0,
    );
    // Invalida o operador anterior antes de esperar pela fila de persistência.
    if (_operator != null && _operator != next) _notifyOperator(null);
    return _serialize(() async {
      final prefs = await _preferences();
      SessionGeneration.check(generation);
      try {
        final data = {...appUser.toJson(), if (DioConfig.isInitialized) '_server': DioConfig.baseUrl};
        if (!await prefs.setBool(_isLoggedInKey, false) ||
            !await prefs.setString(_appUserKey, jsonEncode(data)) ||
            !await prefs.setBool(_isLoggedInKey, true)) {
          throw StateError('Falha ao persistir a sessão.');
        }
        SessionGeneration.check(generation);
      } catch (_) {
        await _remove(prefs);
        rethrow;
      }
      if (revision == _revision) _notifyOperator(appUser);
    });
  }

  Future<void> _remove(SharedPreferences prefs) async {
    final removed = await Future.wait([prefs.remove(_isLoggedInKey), prefs.remove(_appUserKey)]);
    if (_operator != null) _notifyOperator(null);
    if (removed.contains(false)) throw StateError('Falha ao remover a sessão.');
  }

  @override
  Future<AppUser?> loadUserSession() async {
    try {
      await _writes;
      final prefs = await _preferences();
      if (prefs.getBool(_isLoggedInKey) != true) return null;
      final userJson = prefs.getString(_appUserKey);

      if (userJson != null) {
        final decoded = jsonDecode(userJson);
        if (decoded is! Map<String, dynamic>) {
          // Shape inesperado (ex.: gravacao corrompida ou formato antigo).
          // Sessao invalida = limpar e voltar para login.
          await clearUserSession();
          return null;
        }
        if (DioConfig.isInitialized && decoded['_server'] != DioConfig.baseUrl) {
          await clearUserSession();
          return null;
        }
        final profile = decoded['UserSystem'];
        if (decoded['CodLoginApp'] is! int ||
            (decoded['CodUsuario'] != null && decoded['CodUsuario'] is! int) ||
            (profile != null &&
                (profile is! Map ||
                    profile['CodEmpresa'] is! int ||
                    profile['CodUsuario'] is! int ||
                    profile['CodLoginApp'] is! int))) {
          throw const FormatException('Identidade inválida na sessão salva.');
        }
        final appUser = AppUser.fromJson(decoded);
        return appUser;
      }
    } on TypeError catch (_) {
      // Bug NN: substitui string-match `e.toString().contains('bool')...`
      // por captura tipada. TypeError eh lancado quando shape do JSON
      // mudou entre versoes do app (ex.: campo era bool, virou String).
      // Sessao corrompida = limpar e voltar para login.
      await clearUserSession();
    } on FormatException catch (_) {
      // JSON invalido (ex.: gravacao parcial, corrupcao) → mesma acao.
      await clearUserSession();
    } catch (e, s) {
      // Comportamento: retorna null (sessão inválida). Log evita falhas
      // opacas em produção (ex.: SharedPreferences indisponível).
      AppLogger.warning(
        'Falha inesperada ao carregar sessão do utilizador',
        tag: 'UserSessionService',
        error: e,
        stackTrace: s,
      );
    }
    return null;
  }

  @override
  Future<void> updateUserSession(AppUser appUser) async {
    final generation = SessionGeneration.current;
    final saved = await loadUserSession();
    SessionGeneration.check(generation);
    if (saved == null ||
        saved.codLoginApp != appUser.codLoginApp ||
        saved.codUsuario != appUser.codUsuario ||
        (saved.userSystemModel?.codEmpresa != null &&
            saved.userSystemModel?.codEmpresa != appUser.userSystemModel?.codEmpresa)) {
      throw StateError('Operador da sessão divergente.');
    }
    await saveUserSession(appUser);
  }

  @override
  Future<bool> hasActiveSession() async {
    try {
      await _writes;
      final prefs = await _preferences();
      return prefs.getBool(_isLoggedInKey) ?? false;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<bool> isUserLoggedIn() async {
    try {
      final hasSession = await hasActiveSession();
      if (!hasSession) return false;

      final appUser = await loadUserSession();
      return appUser != null;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<void> clearUserSession() async {
    SessionGeneration.advance();
    _revision++;
    _notifyOperator(null);
    final restored = !QueueOperator.hasTicket;
    final revoked = QueueOperator.logout();
    await _serialize(() async => _remove(await _preferences()));
    await revoked;
    if (restored) await QueueRevocations.onConnected();
  }
}
