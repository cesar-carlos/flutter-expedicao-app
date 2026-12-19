import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/domain/services/cart_registration.dart';
import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/models/stock_shortage_quantity.dart';
import 'package:data7_expedicao/domain/repositories/i_stock_shortage_repository.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';

class StockShortageUseCase {
  final IStockShortageRepository repository;
  final IStockShortagePendingStore store;
  final String Function() newOperation;
  final Set<String> _inFlight = {};

  final GuardCartItems? guardItems;
  final EditPermission? beginEdit;
  StockShortageUseCase({
    this.beginEdit,
    this.guardItems,
    required this.repository,
    required this.store,
    required this.newOperation,
  });

  StockShortageCommand prepare({
    required StockShortageContext context,
    required String input,
    required String reason,
    required int user,
    required int login,
    required int sector,
    required String session,
    required Map<String, dynamic> selection,
  }) {
    final total = StockShortageQuantity.parse(input, localized: true);
    if (!total.fitsDemand(physical: context.physical, demand: context.demand)) {
      throw const StockShortageFailure('Informe um total positivo. Separado mais falta não pode superar o solicitado.');
    }
    if (reason.trim().isEmpty || reason.trim().length > 1000) {
      throw const StockShortageFailure('Informe o motivo, com até 1000 caracteres.');
    }
    if (login <= 0 || user <= 0 || sector < 0 || session.trim().isEmpty) {
      throw const StockShortageFailure('Operador ou sessão indisponível. Reconecte antes de registrar.');
    }
    final correction = context.correctionFields.isNotEmpty;
    if (!correction && context.shortage.scaledValue > BigInt.zero) {
      throw const StockShortageFailure('Linha já possui ocorrência. Reabra em Alterar falta.', code: '50090');
    }
    if (!correction &&
        (selection.length != 3 ||
            selection['CodCarrinho'] is! int ||
            (selection['CodCarrinho'] as int) <= 0 ||
            selection['CodCarrinhoPercurso'] is! int ||
            (selection['CodCarrinhoPercurso'] as int) <= 0 ||
            selection['ItemCarrinhoPercurso'] is! String ||
            selection['ItemCarrinhoPercurso'] == '00000' ||
            !RegExp(r'^\d{5}$').hasMatch(selection['ItemCarrinhoPercurso'] as String))) {
      throw const StockShortageFailure('Selecione um carrinho e estágio válidos.');
    }
    return StockShortageCommand(correction ? 'separacao.falta.correcao' : 'separacao.falta.registro', {
      ...context.line.fields,
      ...(correction ? context.correctionFields : selection),
      'CodUsuario': user,
      'CodSetorEstoqueUsuario': sector,
      'SessionId': session,
      'Operacao': newOperation(),
      'Total': total.wireValue,
      'RevisaoEsperada': context.revision,
      'Motivo': reason.trim(),
    }, loginId: login);
  }

  Future<Result<Map<String, dynamic>>> call(
    String scope,
    StockShortageLine line,
    StockShortageCommand command, {
    bool resolveOnly = false,
  }) async {
    if ((command.loginId ?? 0) <= 0) {
      return Failure(const StockShortageFailure('Login original da falta não identificado. Confira a pendência.'));
    }
    if (!const ['separacao.falta.registro', 'separacao.falta.correcao'].contains(command.event) ||
        line.fields.entries.any((entry) => command.payload[entry.key] != entry.value)) {
      return Failure(const StockShortageFailure('Comando pendente não corresponde à linha.'));
    }
    final key = '$scope/${line.key}';
    if (!_inFlight.add(key)) return Failure(const StockShortageFailure('Operação em andamento. Aguarde.'));
    try {
      final allowed = beginEdit?.call(line.company, line.separation);
      return await editCartItems(guardItems, line.company, line.separation, () async {
        final pending = await store.read(scope, line);
        if (pending != null &&
            (pending.loginId != command.loginId ||
                pending.event != command.event ||
                pending.payload.length != command.payload.length ||
                pending.payload.entries.any((entry) => command.payload[entry.key] != entry.value))) {
          return Failure(const StockShortageFailure('Existe uma operação sem confirmação para esta linha.'));
        }
        if (allowed?.call() == false) return Failure(const StockShortageFailure('Separação bloqueada pelo ERP.'));
        if (pending != null || resolveOnly) {
          if (pending == null) {
            return Failure(const StockShortageFailure('Pendência alterada. Consulte os saldos novamente.'));
          }
          final decision = await repository.resolve(pending, allowed: allowed);
          if (decision.isError()) return Failure(decision.exceptionOrNull()!);
          if (allowed?.call() == false) {
            return Failure(const StockShortageFailure('Sessão alterada. Verifique a operação novamente.'));
          }
          await store.remove(scope, line);
          if (decision.getOrNull() != true) {
            return Failure(
              const StockShortageFailure('Falta não aplicada. Recarregue o saldo antes de um novo lançamento.'),
            );
          }
          return Success(<String, dynamic>{...line.fields, 'Operacao': pending.payload['Operacao'], 'Aplicada': true});
        }
        await store.write(scope, line, command);
        if (allowed?.call() == false) {
          await store.remove(scope, line);
          return Failure(const StockShortageFailure('Separação bloqueada pelo ERP.'));
        }
        final result = await repository.execute(command);
        final failure = result.exceptionOrNull();
        if (result.isSuccess() ||
            failure is StockShortageNotSent ||
            (failure is AppFailure && const ['50090', '50091', '50092', 'NOT_FOUND'].contains(failure.code))) {
          await store.remove(scope, line);
        }
        return result;
      });
    } on AppFailure catch (error) {
      return Failure(error);
    } catch (error, stack) {
      return Failure(
        StockShortageFailure(AppFailure.forUser(error), code: 'PENDING_STORAGE', cause: (error: error, stack: stack)),
      );
    } finally {
      _inFlight.remove(key);
    }
  }
}
