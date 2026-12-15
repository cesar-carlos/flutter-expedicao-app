import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';

typedef ActiveDocuments = Iterable<SeparateConsultationModel> Function();

class ActiveSeparations {
  final _sources = <Object, ActiveDocuments>{};

  void watch(Object owner, ActiveDocuments documents) => _sources[owner] = documents;
  void clear() => _sources.clear();
  void remove(Object owner) => _sources.remove(owner);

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
