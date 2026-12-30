import 'package:data7_expedicao/domain/services/session_generation.dart';

final class OperatorAccess {
  void Function()? onChanged;
  int? _user;
  int? _login;
  int? _sector;
  int _revision = 0;
  int get revision => _revision;
  int? _company;
  int? get company => _generation == SessionGeneration.current ? _company : null;
  bool _confirmed = false;
  int? _generation;

  void confirm(int company, {int? user, int? login, int? sector}) {
    if (company <= 0) throw StateError('Empresa inválida.');
    if ((_company, _user, _login, _sector) != (company, user, login, sector)) _revision++;
    _user = user;
    _login = login;
    _sector = sector;
    _confirmed = true;
    _company = company;
    _generation = SessionGeneration.current;
    onChanged?.call();
  }

  void suspend() {
    _revision++;
    _confirmed = false;
    onChanged?.call();
  }

  bool matches(int company, int? user, {int? login, int? sector}) =>
      permits(company) && _user == user && (login == null || _login == login) && (sector == null || _sector == sector);

  bool permits(int company) => _confirmed && !SessionGeneration.changingServer && this.company == company;
}
