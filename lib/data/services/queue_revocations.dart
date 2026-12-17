import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:data7_expedicao/core/network/dio_config.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only logout proofs may survive a restart. They cannot sign assignments.
class QueueRevocations {
  final Dio client;
  final String loginUrl;

  const QueueRevocations(this.client, this.loginUrl);

  String get _prefix => 'fila.logout.${sha256.convert(utf8.encode(loginUrl))}.';

  Future<void> send(Map<String, String> proof) async {
    final key = '$_prefix${proof['Id']}';
    SharedPreferences? storage;
    try {
      storage = await SharedPreferences.getInstance();
      await storage.setString(key, proof['Mac']!);
    } catch (_) {
      // A storage failure must not prevent online logout.
    }
    try {
      await _post(proof);
      await storage?.remove(key);
    } catch (_) {
      if (storage?.getString(key) != proof['Mac']) rethrow;
    }
  }

  static Future<void> onConnected() async {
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
