/// Guards asynchronous work across logout, reauthentication and server changes.
abstract final class SessionGeneration {
  static int _value = 0;
  static int get current => _value;
  static void advance() => _value++;
  static bool changingServer = false;

  static void check(int expected) {
    if (_value != expected || changingServer) throw StateError('A sessão mudou. Entre novamente.');
  }
}
