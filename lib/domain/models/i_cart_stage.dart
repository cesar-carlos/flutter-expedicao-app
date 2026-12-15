import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';

abstract interface class ICartStage {
  int get codEmpresa;
  int get codCarrinho;
  int get codCarrinhoPercurso;
  String get item;
  ExpeditionOrigem get origem;
  int get codOrigem;
  int get codUsuarioInicio;
  ExpeditionSituation get situacao;
  DateTime get dataInicio;
  String get horaInicio;
}
