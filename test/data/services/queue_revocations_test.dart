import 'package:data7_expedicao/data/services/queue_operator.dart';
import 'package:data7_expedicao/data/services/queue_revocations.dart';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const id = '00000000-0000-4000-8000-000000000007';
  const url = 'http://original.test/expedicao/login-app';
  final ticket = '$id.${'07' * 32}';
  late Dio dio;
  late List<Map<String, String>> sent;
  late bool offline;
  var invalid = false;
  late QueueRevocations revocations;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    QueueOperator.clear();
    sent = [];
    offline = false;
    dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          sent.add(options.data as Map<String, String>);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: invalid
                  ? 400
                  : offline
                  ? 503
                  : 204,
            ),
          );
        },
      ),
    );
    revocations = QueueRevocations(dio, url);
  });

  tearDown(() async {
    offline = false;
    await QueueOperator.logout();
    dio.close();
  });

  Future<void> prepare() => QueueOperator.prepare(
    attempt: QueueOperator.beginLogin(),
    ticket: ticket,
    persist: revocations.persist,
    revoke: revocations.send,
  );

  test('only the signed logout survives restart, never revoked on live reconnect', () async {
    await prepare();
    await revocations.recover();
    expect(sent, isEmpty);
    QueueOperator.bind(7, ticket, revoke: revocations.send);
    await revocations.recover();
    expect(sent, isEmpty);
    final storage = await SharedPreferences.getInstance();
    final key = storage.getKeys().single;
    final mac = storage.getString(key)!;
    expect(mac, hasLength(64));
    expect(mac, isNot(ticket.split('.').last));
    // Recreate preferences and discard the active ticket without sending logout.
    QueueOperator.clear();
    SharedPreferences.setMockInitialValues({key: mac});
    offline = true;
    await QueueRevocations(dio, url).recover();
    final restored = await SharedPreferences.getInstance();
    expect(restored.getString(key), mac);
    offline = false;
    await QueueRevocations(dio, 'http://other.test').recover();
    expect(sent, hasLength(1));
    await QueueRevocations(dio, url).recover();
    expect(sent.last, {'Id': id, 'Mac': mac});
    expect(restored.getKeys(), isEmpty);
  });

  test('a false write result with an updated cache cannot acknowledge offline logout', () async {
    offline = true;
    final cache = await SharedPreferences.getInstance();
    revocations = QueueRevocations(
      dio,
      url,
      write: (key, mac) async {
        await cache.setString(key, mac);
        return false;
      },
    );
    await expectLater(prepare(), throwsStateError);
    expect(QueueOperator.available(7), isFalse);
    expect(sent, hasLength(1));
    SharedPreferences.setMockInitialValues({});
    offline = false;
    await QueueOperator.flushRevocations();
    expect(sent, hasLength(2));
    expect(sent.first, sent.last);
    await QueueOperator.flushRevocations();
    expect(sent, hasLength(2));
  });

  test('invalid acknowledgement retains the proof and cancelled login no longer shields it', () async {
    await prepare();
    final attempt = QueueOperator.generation;
    invalid = true;
    await QueueOperator.cancelLogin(attempt);
    expect(QueueOperator.isLiveTicket(id), isFalse);
    final storage = await SharedPreferences.getInstance();
    expect(storage.getKeys(), hasLength(1));
    await revocations.recover();
    expect(storage.getKeys(), hasLength(1));
    invalid = false;
    await revocations.recover();
    expect(storage.getKeys(), isEmpty);
    expect(sent, hasLength(3));
  });

  test('late cancellation never revokes the next candidate', () async {
    final previous = QueueOperator.beginLogin();
    await prepare();
    await QueueOperator.cancelLogin(previous);
    expect(QueueOperator.isLiveTicket(id), isTrue);
    expect(sent, isEmpty);
  });

  test('failed preferences and network survive a restart in the scoped backup', () async {
    final dir = await Directory.systemTemp.createTemp('queue-proof-');
    addTearDown(() => dir.delete(recursive: true));
    Future<Directory> support() async => dir;
    revocations = QueueRevocations(dio, url, support: support, write: (_, _) async => false);
    offline = true;
    await expectLater(prepare(), throwsStateError);
    final proof = sent.single;
    final file = (await dir.list(recursive: true).where((entry) => entry is File).single) as File;
    expect(await file.readAsString(), proof['Mac']);
    SharedPreferences.setMockInitialValues({});
    offline = false;
    await QueueRevocations(dio, 'http://other.test', support: support).recover();
    expect(sent, hasLength(1));
    await QueueRevocations(dio, url, support: support).recover();
    expect(sent.last, proof);
    expect(await file.exists(), isFalse);
  });

  test('lost logout response leaves the proof for an idempotent confirmation', () async {
    await prepare();
    QueueOperator.bind(7, ticket, revoke: revocations.send);
    offline = true;
    await QueueOperator.logout();
    expect(QueueOperator.available(7), isFalse);
    expect(sent, hasLength(1));
    offline = false;
    await revocations.recover();
    await revocations.recover();
    expect(sent, hasLength(2));
    expect(sent.first, sent.last);
  });
}
