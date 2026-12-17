import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Kept in memory only. Never send the login key over Socket.IO.
abstract final class QueueOperator {
  static int _generation = 0;
  static int get generation => _generation;
  static int beginLogin() => ++_generation;
  static bool current(int generation) => generation == _generation;
  static Future<void> Function()? _revoke;
  static final _pending = <Future<void> Function()>{};

  static Future<void> flushRevocations() async {
    await Future.wait(
      _pending.toList().map((send) async {
        try {
          await send();
          _pending.remove(send);
        } catch (_) {
          // Keep only the signed logout for the next online login.
        }
      }),
    );
  }

  static Future<void> logout() {
    clear();
    return flushRevocations();
  }

  static int? _login;
  static String? _ticket;

  static bool available(int login) => _login == login && _ticket != null;

  static void clear() {
    _generation++;
    if (_revoke != null) _pending.add(_revoke!);
    _revoke = null;
    _login = null;
    _ticket = null;
  }

  static void bind(int login, String? ticket, {Future<void> Function(Map<String, String>)? revoke}) {
    clear();
    if (ticket == null || !RegExp(r'^[0-9a-f-]{36}\.[0-9a-f]{64}$').hasMatch(ticket)) return;
    _login = login;
    _ticket = ticket;
    if (revoke != null) {
      final parts = ticket.split('.');
      final proof = {'Id': parts.first, 'Mac': _mac(parts.last, 'logout:${parts.first}')};
      _revoke = () => revoke(proof);
    }
  }

  static String _mac(String secret, String body) {
    final key = List.generate(32, (i) => int.parse(secret.substring(i * 2, i * 2 + 2), radix: 16));
    return Hmac(sha256, key).convert(utf8.encode(body)).toString();
  }

  static Map<String, String> Function(String, String) signer(int login, Map<String, dynamic> command) {
    final ticket = _ticket;
    return (session, response) {
      if (ticket == null || _ticket != ticket || login != _login) {
        throw StateError('Entre novamente para consultar a fila.');
      }
      final parts = ticket.split('.');
      final body = jsonEncode([
        session,
        response,
        command['CodEmpresa'],
        command['CodUsuario'],
        command['CodSetorEstoque'],
        command['EstacaoSeparacao'],
        null,
      ]);
      return {'Id': parts.first, 'Mac': _mac(parts.last, body)};
    };
  }
}
