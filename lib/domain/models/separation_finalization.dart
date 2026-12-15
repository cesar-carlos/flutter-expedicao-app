import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';

typedef SeparationCommand = ({int company, int document, int route, int user, String operation});

class SeparationFinalization {
  const SeparationFinalization(this.command, this.status);
  final SeparationCommand command;
  final String status;
  static const statuses = {'SEPARADO', 'SEPARADO PARCIAL', 'PENDENCIA ESTOQUE'};
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static bool validId(Object? id) => id is int && id > 0 && id <= 2147483647;
  static bool validCommand(SeparationCommand command) =>
      [command.company, command.document, command.route, command.user].every(validId) &&
      _uuid.hasMatch(command.operation);
  static SeparationFinalization? parse(Map<dynamic, dynamic> row) {
    final company = row['CodEmpresa'],
        document = row['CodSepararEstoque'],
        route = row['CodCarrinhoPercurso'],
        user = row['CodUsuario'],
        operation = row['Operacao'],
        status = row['Situacao'];
    if (row.length != 6 ||
        company is! int ||
        !validId(company) ||
        document is! int ||
        !validId(document) ||
        route is! int ||
        !validId(route) ||
        user is! int ||
        !validId(user) ||
        operation is! String ||
        !_uuid.hasMatch(operation) ||
        status is! String ||
        !statuses.contains(status)) {
      return null;
    }
    return SeparationFinalization((
      company: company,
      document: document,
      route: route,
      user: user,
      operation: operation.toLowerCase(),
    ), status);
  }

  bool matches(int company, int document, String current, String origin, ExpeditionCartRouteModel route) {
    if ((origin != "OB" && origin != "CP") ||
        command.company != company ||
        command.document != document ||
        current != status ||
        route.codEmpresa != company ||
        route.codCarrinhoPercurso != command.route ||
        route.origem.code != 'SE' ||
        route.codOrigem != document) {
      return false;
    }
    return compatibleRoute(origin, status, route);
  }

  static bool compatibleRoute(String origin, String status, ExpeditionCartRouteModel route) {
    if (!statuses.contains(status) || !const {'OB', 'CP'}.contains(origin)) return false;
    if (route.situacao.code == status) return true;
    return origin == 'OB' &&
        status != 'PENDENCIA ESTOQUE' &&
        const {
          'EM CONFERENCIA',
          'EM ANDAMENTO',
          'EM PAUSA',
          'CONFERIDO',
          'EM EMBALAGEM',
          'EMBALANDO',
          'EMBALADO',
          'EM ENTREGA',
          'ENTREGUE',
          'FINALIZADA',
        }.contains(route.situacao.code);
  }
}
