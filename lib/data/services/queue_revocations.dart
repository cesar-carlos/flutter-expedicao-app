import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:data7_expedicao/core/network/dio_config.dart';
import 'package:dio/dio.dart';
import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only logout proofs may survive a restart. They cannot sign assignments.
class QueueRevocations {
  final Dio client;
  final String loginUrl;

  final Future<bool> Function(String key, String value)? _write;

  const QueueRevocations(this.client, this.loginUrl, {Future<bool> Function(String, String)? write}) : _write = write;

  String get _prefix => 'fila.logout.${sha256.convert(utf8.encode(loginUrl))}.';

  Future<void> persist(Map<String, String> proof) async {
    final storage = await SharedPreferences.getInstance();
    final key = '$_prefix${proof['Id']}';
    // The legacy preferences cache changes even when the platform rejects a write.
    final write = _write ?? storage.setString;
    if (!await write(key, proof['Mac']!)) {
      throw StateError('Não foi possível registrar a revogação da fila.');
    }
  }

  Future<void> send(Map<String, String> proof) async {
    var stored = false;
    try {
      await persist(proof);
      stored = true;
    } catch (_) {
      // Try online logout even if local storage is unavailable.
    }
    try {
      await _post(proof);
      final storage = await SharedPreferences.getInstance();
      await storage.remove('$_prefix${proof['Id']}');
    } catch (_) {
      if (!stored) rethrow;
    }
  }

  static Future<void> onConnected() async {
    await QueueOperator.flushRevocations();
    if (!DioConfig.isInitialized) return;
    await QueueRevocations(DioConfig.instance, '${DioConfig.baseUrl}/expedicao/login-app').recover();
  }

  Future<void> recover() async {
    try {
      final storage = await SharedPreferences.getInstance();
      final keys = storage.getKeys().where((key) => key.startsWith(_prefix));
      await Future.wait(
        keys.map((key) async {
          final id = key.substring(_prefix.length);
          if (QueueOperator.isLiveTicket(id)) return;
          final mac = storage.getString(key);
          if (mac == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(mac) || !RegExp(r'^[0-9a-f-]{36}$').hasMatch(id)) {
            return;
          }
          await _post({'Id': id, 'Mac': mac});
          await storage.remove(key);
        }),
      );
    } catch (_) {
      // Retry only revocations at the next connection or login.
    }
  }

  Future<void> _post(Map<String, String> proof) async {
    final response = await client
        .post(
          '$loginUrl/fila/revogar',
          data: proof,
          options: Options(
            sendTimeout: const Duration(seconds: 3),
            receiveTimeout: const Duration(seconds: 3),
            followRedirects: false,
          ),
        )
        .timeout(const Duration(seconds: 4));
    if (response.statusCode != 204) throw StateError('Revogação não confirmada.');
  }
}
