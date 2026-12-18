import 'package:uuid/uuid.dart';

import 'package:data7_expedicao/core/network/socket_request_helper.dart';
import 'package:data7_expedicao/core/results/index.dart';

final cartOperationId = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

String? newCartOperation(String? version, {required bool persistent}) {
  if (version == null && !persistent) return null;
  if (version == null || !RegExp(r'^[A-F0-9]{64}$').hasMatch(version)) {
    throw DataFailure(code: 'CART_PENDING', message: 'Recarregue a versão do carrinho antes de confirmar.');
  }
  return const Uuid().v4();
}

bool matchesCartReceipt(Map<String, dynamic> row, Map<String, dynamic> expected) =>
    row.length == expected.length &&
    expected.entries.every((entry) {
      final actual = row[entry.key];
      if (entry.key == 'Operacao') {
        return actual is String && actual.toLowerCase() == (entry.value as String).toLowerCase();
      }
      return actual == entry.value && (entry.value is! int || actual is int);
    });

Map<String, dynamic> cartOperationIdentity(Map<String, dynamic> pending) {
  final operation = pending['Operacao'];
  final item = pending['ItemCarrinhoPercurso'];
  final cancel = pending['cancel'];
  const codes = ['CodEmpresa', 'CodSepararEstoque', 'CodCarrinhoPercurso', 'CodCarrinho', 'CodUsuario'];
  if (operation is! String ||
      !cartOperationId.hasMatch(operation) ||
      cancel is! bool ||
      item is! String ||
      !RegExp(r'^\d{5}$').hasMatch(item) ||
      item == '00000' ||
      codes.any((key) => pending[key] is! int || (pending[key] as int) <= 0) ||
      pending['VersaoEdicao'] is! String ||
      !RegExp(r'^[A-F0-9]{64}$').hasMatch(pending['VersaoEdicao'] as String)) {
    throw DataFailure(message: 'Identificação da tentativa de fechamento inválida.');
  }
  return <String, dynamic>{
    for (final key in codes) key: pending[key],
    'ItemCarrinhoPercurso': item,
    'Operacao': operation,
  };
}

/// Decide a tentativa sob a trava do servidor, sem repetir o fechamento.
Future<bool> resolveCartOperation(Map<String, dynamic> pending, String session, {Object? socket}) async {
  final identity = cartOperationIdentity(pending);
  final cancel = pending['cancel'] as bool;
  final rows = await SocketRequestHelper.mutation<Map<String, dynamic>>(
    baseEvent: 'separacao.carrinho.${cancel ? "cancelar" : "salvar"}.resolver',
    expectedSession: session,
    singleElementList: true,
    entityJson: identity,
    fromJson: (row) => row,
    socket: socket,
  );
  final applied = rows.length == 1 ? rows.single['Aplicada'] : null;
  if (applied is! bool || !matchesCartReceipt(rows.single, {...identity, 'Aplicada': applied})) {
    throw DataFailure(message: 'Resolução do fechamento inválida. Confira o carrinho.');
  }
  return applied;
}
