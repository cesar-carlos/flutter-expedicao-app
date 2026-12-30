import 'package:data7_expedicao/domain/models/stock_shortage.dart';

enum RecoveryOutcome {
  shortageArchivedApplied('F9 aplicado antes do cancelamento pelo ERP'),
  shortageArchivedSealed('F9 não aplicado. Separação cancelada pelo ERP'),
  scanArchivedApplied('Bipagem aplicada antes do cancelamento pelo ERP'),
  scanArchivedSealed('Bipagem não aplicada. Separação cancelada pelo ERP'),
  shortageRemoved('Marca de falta removida e saldo conferido'),
  shortageApplied('F9 aplicado'),
  shortageSealed('F9 não aplicado'),
  scanApplied('Bipagem aplicada'),
  scanSealed('Bipagem não aplicada'),
  scanRemoved('Bipagem aplicada e depois removida'),
  scanClosed('Bipagem aplicada, leitura já encerrada');

  const RecoveryOutcome(this.title);
  final String title;
}

class RecoveryNotice {
  const RecoveryNotice(this.key, this.line, this.outcome, this.current, this.acknowledge);
  final String key;
  final StockShortageLine line;
  final RecoveryOutcome outcome;
  final bool Function() current;
  final Future<void> Function() acknowledge;
}

abstract interface class IRecoveryInbox {
  Stream<RecoveryNotice> get results;
  Future<void> save(String scope, int login, StockShortageLine line, String uuid, RecoveryOutcome outcome);
  Future<void> restore(String scope, int company, int login, bool Function() current);
}
