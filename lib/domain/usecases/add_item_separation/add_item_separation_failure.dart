import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/core/results/index.dart';

enum AddItemSeparationFailureType {
  invalidParams('Parâmetros inválidos'),
  userNotFound('Usuário não encontrado'),
  separateItemNotFound('Item de separação não encontrado'),
  insufficientQuantity('Quantidade insuficiente disponível'),
  insertSeparationItemFailed('Falha ao inserir item de separação'),
  balanceReadFailed('Falha ao consultar o saldo'),
  networkError('Erro de rede'),
  unknownError('Erro desconhecido');

  const AddItemSeparationFailureType(this.description);
  final String description;
}

class AddItemSeparationFailure extends AppFailure {
  final AddItemSeparationFailureType type;
  final String? details;

  const AddItemSeparationFailure({
    required this.type,
    required super.message,
    this.details,
    super.code,
    super.exception,
  });

  factory AddItemSeparationFailure.invalidParams(String details) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.invalidParams,
      message: 'Parâmetros inválidos para adição de itens',
      details: details,
      code: 'ADD_ITEM_SEPARATION_INVALID_PARAMS',
    );
  }

  factory AddItemSeparationFailure.userNotFound() {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.userNotFound,
      message: 'Usuário não encontrado',
      code: 'ADD_ITEM_SEPARATION_USER_NOT_FOUND',
    );
  }

  factory AddItemSeparationFailure.separateItemNotFound(int codProduto) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.separateItemNotFound,
      message: 'Item de separação não encontrado',
      details: 'Produto código: $codProduto',
      code: 'ADD_ITEM_SEPARATION_ITEM_NOT_FOUND',
    );
  }

  factory AddItemSeparationFailure.insufficientQuantity({
    required StockShortageQuantity requested,
    required StockShortageQuantity available,
    required int codProduto,
  }) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.insufficientQuantity,
      message: 'Quantidade insuficiente disponível',
      details: 'Produto $codProduto: solicitado ${requested.wireValue}, disponível ${available.wireValue}',
      code: 'ADD_ITEM_SEPARATION_INSUFFICIENT_QUANTITY',
    );
  }

  factory AddItemSeparationFailure.insertSeparationItemFailed(String details, [Exception? originalException]) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.insertSeparationItemFailed,
      message: 'Falha ao inserir item de separação',
      details: details,
      code: 'ADD_ITEM_SEPARATION_INSERT_FAILED',
      exception: originalException,
    );
  }

  factory AddItemSeparationFailure.balanceReadFailed(String details, [Exception? originalException]) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.balanceReadFailed,
      message: 'Falha ao consultar quantidades de separação',
      details: details,
      code: 'ADD_ITEM_SEPARATION_BALANCE_READ_FAILED',
      exception: originalException,
    );
  }

  factory AddItemSeparationFailure.networkError(String details, [Exception? originalException]) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.networkError,
      message: 'Erro de rede',
      details: details,
      code: 'ADD_ITEM_SEPARATION_NETWORK_ERROR',
      exception: originalException,
    );
  }

  factory AddItemSeparationFailure.unknown(String details, [Exception? originalException]) {
    return AddItemSeparationFailure(
      type: AddItemSeparationFailureType.unknownError,
      message: 'Erro desconhecido',
      details: details,
      code: 'ADD_ITEM_SEPARATION_UNKNOWN_ERROR',
      exception: originalException,
    );
  }

  bool get isNetworkError => type == AddItemSeparationFailureType.networkError;

  bool get isValidationError => type == AddItemSeparationFailureType.invalidParams;

  bool get isBusinessError => [
    AddItemSeparationFailureType.separateItemNotFound,
    AddItemSeparationFailureType.insufficientQuantity,
    AddItemSeparationFailureType.userNotFound,
  ].contains(type);

  bool get isOperationError => [
    AddItemSeparationFailureType.insertSeparationItemFailed,
    AddItemSeparationFailureType.balanceReadFailed,
  ].contains(type);

  @override
  String get userMessage {
    if (code == '50092' || code == 'SCAN_UNCONFIRMED') return message;
    switch (type) {
      case AddItemSeparationFailureType.invalidParams:
        return 'Dados inválidos para adicionar item';
      case AddItemSeparationFailureType.userNotFound:
        return 'Usuário não autenticado';
      case AddItemSeparationFailureType.separateItemNotFound:
        return 'Item não encontrado para separação';
      case AddItemSeparationFailureType.insufficientQuantity:
        return 'Quantidade de separação excedida';
      case AddItemSeparationFailureType.insertSeparationItemFailed:
        return UserFacingMessage.prefer(details, 'Falha ao registrar item na separação');
      case AddItemSeparationFailureType.balanceReadFailed:
        return UserFacingMessage.prefer(details, 'Falha ao consultar quantidades');
      case AddItemSeparationFailureType.networkError:
        return UserFacingMessage.prefer(details, 'Não foi possível conectar ao servidor. Tente novamente.');
      case AddItemSeparationFailureType.unknownError:
        return UserFacingMessage.prefer(details, 'Não foi possível adicionar o item. Tente novamente.');
    }
  }

  @override
  String toString() {
    final buffer = StringBuffer('AddItemSeparationFailure(type: ${type.description}, message: $message');
    if (details != null) {
      buffer.write(', details: $details');
    }
    buffer.write(')');
    return buffer.toString();
  }
}
