import 'package:data7_expedicao/domain/models/user_system_models.dart';

class NextSeparationUserParams {
  final int codLoginApp;
  final int codEmpresa;
  final int codUsuario;
  final int? codSetorEstoque;
  final UserSystemModel? userSystemModel;

  const NextSeparationUserParams({
    required this.codLoginApp,
    required this.codEmpresa,
    required this.codUsuario,
    this.codSetorEstoque,
    this.userSystemModel,
  });

  bool get isValid => validationErrors.isEmpty;

  List<String> get validationErrors {
    final errors = <String>[];

    if (codLoginApp <= 0) errors.add('Login inválido');
    if (codEmpresa <= 0) errors.add('Código da empresa deve ser maior que zero');
    if (codUsuario <= 0) errors.add('Código do usuário deve ser maior que zero');
    if (userSystemModel == null) errors.add('Dados do usuário do sistema não fornecidos');
    return errors;
  }

  bool get hasValidSector => codSetorEstoque != null && codSetorEstoque! > 0;

  String get description {
    return 'NextSeparationUserParams('
        'codUsuario: $codUsuario, '
        'codEmpresa: $codEmpresa, '
        'codSetorEstoque: $codSetorEstoque, '
        'userSystemModel: ${userSystemModel?.nomeUsuario ?? "null"}'
        ')';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NextSeparationUserParams &&
        other.codLoginApp == codLoginApp &&
        other.codUsuario == codUsuario &&
        other.codEmpresa == codEmpresa &&
        other.codSetorEstoque == codSetorEstoque &&
        other.userSystemModel == userSystemModel;
  }

  @override
  int get hashCode => Object.hash(codLoginApp, codUsuario, codEmpresa, codSetorEstoque, userSystemModel);

  @override
  String toString() => description;
}
