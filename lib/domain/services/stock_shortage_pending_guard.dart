import 'package:data7_expedicao/domain/models/stock_shortage.dart';
import 'package:data7_expedicao/domain/services/i_app_config_service.dart';
import 'package:data7_expedicao/domain/services/i_stock_shortage_pending_store.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';

class StockShortagePendingGuard {
  final IStockShortagePendingStore store;
  final IAppConfigService config;
  final IUserSessionService users;
  const StockShortagePendingGuard({required this.store, required this.config, required this.users});

  String scopeFor(int user) => '${config.getApiConfig().fullUrl}|$user';

  Future<void> ensureResolved(int company, int separation, {String? item}) async {
    final user = (await users.loadUserSession())?.userSystemModel;
    if (user == null) throw const StockShortageFailure('Operador não identificado.');
    final scope = scopeFor(user.codUsuario);
    final pending = item == null
        ? await store.hasPending(scope, company, separation)
        : await store.read(scope, StockShortageLine(company, separation, item)) != null;
    if (pending) {
      throw const StockShortageFailure(
        'Resolva a operação de falta pendente antes de continuar.',
        code: 'SHORTAGE_PENDING',
      );
    }
  }
}
