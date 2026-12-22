import 'package:data7_expedicao/domain/services/session_generation.dart';

final class OperatorAccess {
  int _revision = 0;
  int get revision => _revision;
  int? _company;
  int? get company => _generation == SessionGeneration.current ? _company : null;
  bool _confirmed = false;
  int? _generation;

  void confirm(int company) {
    if (company <= 0) throw StateError('Empresa inválida.');
    if (_company != company) _revision++;
    _confirmed = true;
    _company = company;
    _generation = SessionGeneration.current;
  }

  void suspend() {
    _revision++;
    _confirmed = false;
  }

  bool permits(int company) => _confirmed && !SessionGeneration.changingServer && this.company == company;
}
