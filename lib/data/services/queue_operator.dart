import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Kept in memory only. Never send the login key over Socket.IO.
abstract final class QueueOperator {
  static int? _login;
  static String? _ticket;

  static bool available(int login) => _login == login && _ticket != null;

  static void clear() {
    _login = null;
    _ticket = null;
  }

  static void bind(int login, String? ticket) {
    clear();
    if (ticket == null || !RegExp(r'^[0-9a-f-]{36}\.[0-9a-f]{64}$').hasMatch(ticket)) return;
    _login = login;
    _ticket = ticket;
  }

  static Map<String, String> Function(String, String) signer(int login, Map<String, dynamic> command) {
    final ticket = _ticket;
    return (session, response) {
      if (ticket == null || _ticket != ticket || login != _login) {
        throw StateError('Entre novamente para consultar a fila.');
      }
      final parts = ticket.split('.');
      final key = List.generate(32, (i) => int.parse(parts.last.substring(i * 2, i * 2 + 2), radix: 16));
      final body = jsonEncode([
        session,
        response,
        command['CodEmpresa'],
        command['CodUsuario'],
        command['CodSetorEstoque'],
        command['EstacaoSeparacao'],
        null,
      ]);
      return {'Id': parts.first, 'Mac': Hmac(sha256, key).convert(utf8.encode(body)).toString()};
    };
  }
}
