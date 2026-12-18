import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';

typedef ActiveDocuments = Iterable<SeparateConsultationModel> Function();

class ActiveSeparations {
  final _sources = <Object, ActiveDocuments>{};

  void watch(Object owner, ActiveDocuments documents) => _sources[owner] = documents;
  // O cancelamento do documento é terminal, inclusive se chegar uma página antiga.
  final _cancelled = <(int, int), SeparateConsultationModel>{};
  final _checking = <(int, int)>{};
  final _editing = <Object, (int, int)>{};
  final _listeners = <Object, void Function()>{};

  Future<void> Function(int, int)? revalidate;

  void observe(Object owner, void Function() changed) => _listeners[owner] = changed;
  void edit(Object owner, int company, int document) => _editing[owner] = (company, document);
  Set<(int, int)> get editing => _editing.values.toSet();

  bool cancelled(int company, int document) => _cancelled.containsKey((company, document));
  bool blocked(int company, int document) => cancelled(company, document) || _checking.contains((company, document));
  SeparateConsultationModel current(SeparateConsultationModel row) =>
      _cancelled[(row.codEmpresa, row.codSepararEstoque)] ?? row;

  void accept(SeparateConsultationModel row) {
    if (row.situacao.code != 'CANCELADA' || row.codEmpresa <= 0 || row.codSepararEstoque <= 0) return;
    final key = (row.codEmpresa, row.codSepararEstoque);
    if (_cancelled.containsKey(key)) return;
    _cancelled[key] = row;
    _checking.remove(key);
    _notify();
  }

  // Chamado depois da espera pelo socket e antes de marcar o envio da operação.
  // Consultas e resolução de UUID continuam disponíveis para a recuperação.
  int _connection = 0;
  int _identity = 0;
  int get identity => _identity;
  void Function()? prepareMutation(String event, Map<String, dynamic> row) {
    final route =
        event.startsWith('carrinho.percurso.') &&
        row['Origem'] == 'SE' &&
        const {'insert', 'update', 'delete'}.contains(event.split('.').last);
    if (!route &&
        !const {
          'separar.insert',
          'separar.update',
          'separar.delete',
          'separacao.item.update',
          'separacao.iniciar',
          'separacao.finalizar',
          'separacao.carrinho.abrir',
          'separacao.carrinho.salvar',
          'separacao.carrinho.cancelar',
          'separacao.item.insert',
          'separacao.item.delete',
          'separacao.falta.registro',
          'separacao.falta.correcao',
        }.contains(event)) {
      return null;
    }
    final company = row['CodEmpresa'];
    final id = row[route ? 'CodOrigem' : 'CodSepararEstoque'];
    if (company is! int || id is! int) return null;
    final connection = _connection;
    final initiallyBlocked = blocked(company, id);
    return () {
      if (connection != _connection || initiallyBlocked || blocked(company, id)) {
        throw StateError(
          cancelled(company, id) ? 'Separação cancelada pelo ERP.' : 'Revalide a separação após reconectar.',
        );
      }
    };
  }

  void suspendEditors() {
    _connection++;
    _checking.addAll(editing);
    _notify();
  }

  void verified(int company, int document) {
    if (_checking.remove((company, document))) _notify();
  }

  void _notify() {
    for (final owner in _listeners.keys.toList()) {
      _listeners[owner]?.call();
    }
  }

  void clear() {
    _identity++;
    _connection++;
    revalidate = null;
    _sources.clear();
    _checking.clear();
    _editing.clear();
    _cancelled.clear();
    _notify();
    _listeners.clear();
  }

  void remove(Object owner) {
    _sources.remove(owner);
    _editing.remove(owner);
    _listeners.remove(owner);
  }

  List<SeparateConsultationModel> snapshot() {
    final unique = <(int, int), SeparateConsultationModel>{};
    for (final source in _sources.values.toList()) {
      for (final row in source()) {
        final key = (row.codEmpresa, row.codSepararEstoque);
        if (row.situacao.code == 'SEPARANDO' || !unique.containsKey(key)) unique[key] = row;
      }
    }
    return unique.values.toList();
  }
}
