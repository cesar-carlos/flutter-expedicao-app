import 'package:data7_expedicao/domain/models/separate_progress_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';

// V18 libera todo o percurso CP com físico, inclusive o estágio que contém só QE.
bool savedRegistration(ExpeditionCartSituation? registration, SeparateProgressConsultationModel? progress) {
  final stored =
      progress?.origem.code == 'CP' && const {'SEPARADO', 'SEPARADO PARCIAL'}.contains(progress?.situacao.code);
  return registration == (stored ? ExpeditionCartSituation.liberado : ExpeditionCartSituation.separado);
}

typedef CheckPendingCart = Future<void> Function(int company, int document);

typedef GuardCartItems = Future<T> Function<T>(int company, int document, Future<T> Function() edit);

Future<T> editCartItems<T>(GuardCartItems? guard, int company, int document, Future<T> Function() edit) =>
    guard == null ? edit() : guard(company, document, edit);
