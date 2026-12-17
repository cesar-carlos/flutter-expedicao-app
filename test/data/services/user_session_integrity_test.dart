import 'dart:async';

import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:data7_expedicao/data/services/user_session_service.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/presentation/viewmodels/controllers/api_config_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Storage extends Fake implements SharedPreferences {
  final values = <String, Object>{};
  int writes = 0;
  int failAt = 0;
  Completer<void>? gate;
  @override
  Future<bool> setBool(String key, bool value) async {
    values[key] = value;
    return ++writes != failAt;
  }

  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    await gate?.future;
    return ++writes != failAt;
  }

  @override
  bool? getBool(String key) => values[key] as bool?;
  @override
  String? getString(String key) => values[key] as String?;
  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }
}

class _Config extends Fake implements IAppConfigService {
  @override
  Future<void> saveApiConfig(ApiConfig config) async {}
  @override
  Future<void> clearConfig() async {}
}

void main() {
  final user = AppUser(codLoginApp: 1, ativo: Situation.ativo, nome: 'Ana', codUsuario: 1);
  late _Storage storage;
  late UserSessionService sessions;
  setUp(() {
    storage = _Storage();
    sessions = UserSessionService(preferences: () async => storage);
  });
  tearDown(QueueOperator.clear);

  for (final write in [1, 2, 3]) {
    test('failed session write $write removes partial cached data', () async {
      storage.failAt = write;
      await expectLater(sessions.saveUserSession(user), throwsStateError);
      expect(storage.values, isEmpty);
      expect(await sessions.hasActiveSession(), isFalse);
      expect(await sessions.loadUserSession(), isNull);
      await sessions.saveUserSession(user);
      expect(await sessions.isUserLoggedIn(), isTrue);
    });
  }

  test('logout during a write never restores the old operator', () async {
    storage.gate = Completer<void>();
    final pending = sessions.saveUserSession(user);
    await Future<void>.delayed(Duration.zero);
    final logout = sessions.clearUserSession();
    storage.gate!.complete();
    await expectLater(pending, throwsStateError);
    await logout;
    expect(storage.values, isEmpty);
  });

  test('endpoint change and reset clear credentials before reconnecting', () async {
    final events = <String>[];
    final controller =
        ApiConfigController(
            _Config(),
            notify: () {},
            setError: (message) {
              if (message.isNotEmpty) events.add(message);
            },
            reconnect: () {
              expect(QueueOperator.available(1), isFalse);
              expect(storage.values, isEmpty);
              events.add('connect');
            },
          )
          ..beforeServerChange = () async {
            events.add('logout');
            await sessions.clearUserSession();
          };
    Future<void> save() => controller.saveConfig(
      apiUrl: 'other.test',
      apiPort: '4000',
      useHttps: true,
      runConnectionTest: () async => true,
    );
    await sessions.saveUserSession(user);
    QueueOperator.bind(1, '00000000-0000-4000-8000-000000000001.${'01' * 32}');
    final old = SessionGeneration.current;
    await save();
    expect(SessionGeneration.current, greaterThan(old));
    await save();
    expect(events, ['logout', 'connect']);
    await controller.resetServerConfig();
    expect(events, ['logout', 'connect', 'logout', 'connect']);
    expect(SessionGeneration.changingServer, isFalse);
  });
}
