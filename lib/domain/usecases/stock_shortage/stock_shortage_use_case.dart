import 'package:data7_expedicao/domain/services/shortage_deletion.dart';
import 'package:data7_expedicao/domain/services/separation_line_edits.dart';
import 'dart:async';
import 'package:data7_expedicao/domain/services/recovery_inbox.dart';
import 'package:data7_expedicao/domain/services/active_separations.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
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
  final _inFlight = <String, Completer<void>>{};
  bool _enter(String key) {
    if (_inFlight.containsKey(key)) return false;
    _inFlight[key] = Completer<void>();
    return true;
  }

  final Future<void> Function(StockShortageCommand command, bool background, bool Function() current) review;
  final Future<bool> Function(String scope, StockShortageCommand command, bool Function() current)? archiveCancelled;
  final ShortageDeletion? deletion;
  final IRecoveryInbox inbox;

  Future<Result<bool>> _decision(StockShortageCommand pending, bool Function()? current) async {
    final applied = pending.applied;
    if (applied != null) return Success(applied);
    return repository.resolve(pending, allowed: current);
  }

  Future<void> _finish(
    String scope,
    StockShortageLine line,
    StockShortageCommand command,
    bool Function() current, {
    bool background = false,
    bool? applied,
  }) async {
    if (!current()) throw const StockShortageFailure('Sessão alterada. Confira a pendência.');
    Future<void> verifyStored(bool? expected) async {
      final latest = await store.read(scope, line);
      if (!current() ||
          latest == null ||
          latest.applied != expected ||
          latest.loginId != command.loginId ||
          latest.event != command.event ||
          latest.payload.length != command.payload.length ||
          command.payload.entries.any((e) => latest.payload[e.key] != e.value)) {
        throw const StockShortageFailure('Sessão ou pendência alterada. Consulte os saldos novamente.');
      }
    }

    final confirmed = applied ?? true;
    if (command.applied == null) {
      await verifyStored(null);
      await store.write(scope, line, command.decided(confirmed));
      if (!current()) throw const StockShortageFailure('Sessão alterada. Confira a pendência.');
    }
    var archived = false;
    try {
      final archive = archiveCancelled;
      archived = background && archive != null && await archive(scope, command.decided(confirmed), current);
      if (!archived) await review(command, background, current);
    } catch (error) {
      throw StockShortageFailure(
        'Não foi possível confirmar os saldos e o carrinho. Verifique novamente.',
        code: 'REVIEW_PENDING',
        cause: error,
      );
    }
    await verifyStored(confirmed);
    if (applied != null) {
      await inbox.save(
        scope,
        command.loginId!,
        line,
        command.payload['Operacao'] as String,
        archived
            ? (applied ? RecoveryOutcome.shortageArchivedApplied : RecoveryOutcome.shortageArchivedSealed)
            : (applied ? RecoveryOutcome.shortageApplied : RecoveryOutcome.shortageSealed),
      );
      await verifyStored(confirmed);
    }
    await store.remove(scope, line);
    if (applied != null && current()) await inbox.restore(scope, line.company, command.loginId!, current);
  }

  final GuardCartItems? guardItems;
  final EditPermission? beginEdit;
  final SeparationLineEdits lineEdits;
  StockShortageUseCase({
    SeparationLineEdits? lineEdits,
    this.deletion,
    this.archiveCancelled,
    required this.inbox,
    this.beginEdit,
    this.guardItems,
    required this.review,
    required this.repository,
    required this.store,
    required this.newOperation,
  }) : lineEdits = lineEdits ?? SeparationLineEdits();

  // A resolução não executa a falta. Pode ocorrer mesmo com o documento
  // fechado, sem obter uma autorização para editar ou recriar o lançamento.
  Future<void> recover({
    int? document,
    required String scope,
    required int company,
    required int login,
    required int user,
    required int sector,
    required bool Function() current,
  }) async {
    if (login <= 0 || company <= 0 || user <= 0 || !current()) return;
    await inbox.restore(scope, company, login, current);
    for (final line in await store.lines(scope, company)) {
      if (document != null && line.separation != document) continue;
      if (!current()) return;
      final key = '$scope/${line.key}';
      final previous = _inFlight[key];
      if (previous != null) await previous.future;
      if (!current()) return;
      if (!_enter(key)) continue;
      try {
        final command = await store.read(scope, line);
        if (command == null ||
            command.loginId != login ||
            !current() ||
            !const {
              ShortageDeletion.event,
              'separacao.falta.registro',
              'separacao.falta.correcao',
            }.contains(command.event) ||
            command.payload['CodUsuario'] != user ||
            command.payload['CodSetorEstoqueUsuario'] != sector ||
            line.fields.entries.any((e) => command.payload[e.key] != e.value)) {
          continue;
        }
        if (command.event == ShortageDeletion.event) {
          await deletion?.run(scope, line, command, current, background: true);
          continue;
        }
        final decision = await _decision(command, current);
        if (!current() || decision.isError()) continue;
        await _finish(scope, line, command, current, background: true, applied: decision.getOrThrow());
      } catch (error, stack) {
        AppLogger.warning(
          'Falha ao recuperar pendência F9',
          tag: 'StockShortageUseCase',
          error: error,
          stackTrace: stack,
        );
      } finally {
        _inFlight.remove(key)?.complete();
      }
    }
  }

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
    if (resolveOnly && command.event == ShortageDeletion.event) {
      final service = deletion;
      if (service == null) return Failure(ShortageDeletion.pending);
      final allowed = beginEdit?.call(line.company, line.separation);
      return safeCall(() async {
        await service.run(scope, line, command, () => allowed?.call() != false);
        return <String, dynamic>{...line.fields, 'Cancelada': true};
      });
    }
    if (!const ['separacao.falta.registro', 'separacao.falta.correcao'].contains(command.event) ||
        line.fields.entries.any((entry) => command.payload[entry.key] != entry.value)) {
      return Failure(const StockShortageFailure('Comando pendente não corresponde à linha.'));
    }
    final key = '$scope/${line.key}';
    if (!_enter(key)) return Failure(const StockShortageFailure('Operação em andamento. Aguarde.'));
    void Function()? release;
    try {
      release = lineEdits.acquire(line.company, line.separation, line.item, shortage: true);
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
        if (pending != null || resolveOnly || command.applied != null) {
          if (pending == null) {
            return Failure(const StockShortageFailure('Pendência alterada. Consulte os saldos novamente.'));
          }
          final decision = await _decision(pending, allowed);
          if (decision.isError()) return Failure(decision.exceptionOrNull()!);
          if (allowed?.call() == false) {
            return Failure(const StockShortageFailure('Sessão alterada. Verifique a operação novamente.'));
          }
          await _finish(scope, line, pending, () => allowed?.call() != false, applied: decision.getOrThrow());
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
        if (allowed?.call() == false) {
          if (result.exceptionOrNull() is StockShortageNotSent) await store.remove(scope, line);
          return Failure(const StockShortageFailure('Sessão alterada. Verifique a falta na sessão original.'));
        }
        final failure = result.exceptionOrNull();
        if (result.isSuccess()) {
          await _finish(scope, line, command, () => allowed?.call() != false);
        } else if (failure is StockShortageNotSent ||
            (failure is AppFailure && const ['50090', '50092', 'NOT_FOUND'].contains(failure.code))) {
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
      release?.call();
      _inFlight.remove(key)?.complete();
    }
  }
}
