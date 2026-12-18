import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';

import 'package:crypto/crypto.dart';

/// Kept in memory only. Never send the login key over Socket.IO.
abstract final class QueueOperator {
  static final changes = ValueNotifier<int>(0);
  static Timer? _expiry;
  static DateTime? _deadline;
  static int _generation = 0;
  static int get generation => _generation;
  static Future<void> cancelLogin(int attempt) async {
    if (!current(attempt)) return;
    _discardCandidate();
    _generation++;
    await flushRevocations();
  }

  static int beginLogin() {
    SessionGeneration.check(SessionGeneration.current);
    SessionGeneration.advance();
    clear();
    return _generation;
  }

  static String? _candidateId;
  static Future<void> Function()? _cancelCandidate;

  static bool isLiveTicket(String id) => _candidateId == id || _ticket?.split('.').first == id;

  static void _discardCandidate() {
    if (_cancelCandidate != null) _pending.add(_cancelCandidate!);
    _candidateId = null;
    _cancelCandidate = null;
  }

  static final _format = RegExp(r'^[0-9a-f-]{36}\.[0-9a-f]{64}$');

  static Future<void> prepare({
    required int attempt,
    required String? ticket,
    required Future<void> Function(Map<String, String>) persist,
    required Future<void> Function(Map<String, String>) revoke,
  }) async {
    if (ticket == null || !_format.hasMatch(ticket)) return;
    final parts = ticket.split('.');
    final proof = {'Id': parts.first, 'Mac': _mac(parts.last, 'logout:${parts.first}')};
    Future<void> cancel() => revoke(proof);
    if (!current(attempt)) {
      _pending.add(cancel);
      await flushRevocations();
      throw StateError('Login substituído.');
    }
    _candidateId = parts.first;
    _cancelCandidate = cancel;
    try {
      await persist(proof);
      if (!current(attempt)) throw StateError('Login substituído.');
    } catch (_) {
      if (current(attempt)) _discardCandidate();
      _pending.add(cancel);
      await flushRevocations();
      rethrow;
    }
  }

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
  static int? _user;
  static int? get user => _user;
  static String? _ticket;

  static bool get hasTicket => _ticket != null || _candidateId != null;

  static bool available(int login) => _login == login && _ticket != null && _deadline?.isAfter(DateTime.now()) == true;

  static String refreshProof(int user, int? company) {
    if (company == null || company <= 0 || user != _user || !available(_login ?? 0)) {
      throw StateError('Sessao da fila indisponivel.');
    }
    final parts = _ticket!.split('.');
    final mac = _mac(parts.last, jsonEncode(['refresh', parts.first, user, company]));
    return '${parts.first}.$mac';
  }

  static void clear() {
    _generation++;
    _discardCandidate();
    if (_revoke != null) _pending.add(_revoke!);
    _revoke = null;
    _login = null;
    _user = null;
    _ticket = null;
    _expiry?.cancel();
    _deadline = null;
    changes.value++;
  }

  static void bind(int login, String? ticket, {int? user, Future<void> Function(Map<String, String>)? revoke}) {
    if (_candidateId != null && ticket?.split('.').first == _candidateId) {
      _candidateId = null;
      _cancelCandidate = null;
    }
    clear();
    if (ticket == null || !_format.hasMatch(ticket)) return;
    _login = login;
    _user = user;
    _ticket = ticket;
    const lifetime = Duration(hours: 24);
    _deadline = DateTime.now().add(lifetime);
    _expiry = Timer(lifetime, () => unawaited(logout()));
    changes.value++;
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
    final generation = _generation;
    return (session, response) {
      if (!current(generation) || ticket == null || _ticket != ticket || !available(login)) {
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
        command['CodSepararEstoque'],
        if (command.containsKey('CodSepararEstoque')) 'revalidar',
      ]);
      return {'Id': parts.first, 'Mac': _mac(parts.last, body)};
    };
  }
}
