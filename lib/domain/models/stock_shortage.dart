import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';

class StockShortageLine {
  final int company;
  final int separation;
  final String item;

  StockShortageLine(this.company, this.separation, this.item) {
    if (company <= 0 || separation <= 0 || !RegExp(r'^\d{5}$').hasMatch(item)) {
      throw const StockShortageFailure('Identificação da linha inválida.');
    }
  }

  String get key => '$company/$separation/$item';
  Map<String, dynamic> get fields => {'CodEmpresa': company, 'CodSepararEstoque': separation, 'Item': item};
}

class StockShortageContext {
  final String? reason;
  final String? markVersion;
  final StockShortageLine line;
  final String revision;
  final String description;
  final String unit;
  final int product;
  final int location;
  final StockShortageQuantity demand;
  final StockShortageQuantity physical;
  final StockShortageQuantity shortage;
  final Map<String, dynamic> correctionFields;

  StockShortageContext({
    this.reason,
    this.markVersion,
    required this.line,
    required this.revision,
    required this.description,
    required this.unit,
    required this.product,
    required this.location,
    required this.demand,
    required this.physical,
    required this.shortage,
    required Map<String, dynamic> correctionFields,
  }) : correctionFields = Map.unmodifiable(correctionFields);
}

class StockShortageCommand {
  final String event;
  final Map<String, dynamic> payload;

  // Metadado local. Não faz parte do contrato Socket.IO.
  final int? loginId;
  final bool? applied;
  StockShortageCommand(this.event, Map<String, dynamic> payload, {this.loginId, this.applied})
    : payload = Map.unmodifiable(payload);

  StockShortageCommand decided(bool value) => StockShortageCommand(event, payload, loginId: loginId, applied: value);
}

/// A tentativa atual foi interrompida antes de chamar o transporte.
class StockShortageNotSent extends StockShortageFailure {
  const StockShortageNotSent(Object cause)
    : super(
        'Falta não enviada. Confira a separação antes de tentar novamente.',
        code: 'SHORTAGE_NOT_SENT',
        cause: cause,
      );
}

class StockShortageFailure extends AppFailure {
  const StockShortageFailure(String message, {String code = 'INVALID_PAYLOAD', Object? cause})
    : super(message: message, code: code, exception: cause);
}
