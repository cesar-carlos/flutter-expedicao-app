typedef ConfirmCartSave = Future<bool> Function(int physicalCount, int shortageCount);

class SaveSeparationCartParams {
  final int codUsuarioInicio;
  final int codCarrinho;
  final int codEmpresa;
  final int codCarrinhoPercurso;
  final String itemCarrinhoPercurso;
  final int codSepararEstoque;

  const SaveSeparationCartParams({
    required this.codUsuarioInicio,
    required this.codCarrinho,
    required this.codEmpresa,
    required this.codCarrinhoPercurso,
    required this.itemCarrinhoPercurso,
    required this.codSepararEstoque,
  });

  bool get isValid => validationErrors.isEmpty;

  List<String> get validationErrors {
    final errors = <String>[];

    if (codUsuarioInicio <= 0) errors.add('Operador de abertura inválido');
    if (codCarrinho <= 0) errors.add('Carrinho inválido');
    if (codEmpresa <= 0) {
      errors.add('Código da empresa deve ser maior que zero');
    }

    if (codCarrinhoPercurso <= 0) {
      errors.add('Código do carrinho percurso deve ser maior que zero');
    }

    if (!RegExp(r'^\d{5}$').hasMatch(itemCarrinhoPercurso) || itemCarrinhoPercurso == '00000') {
      errors.add('Estágio inválido. Recarregue o carrinho.');
    }
    if (codSepararEstoque <= 0) {
      errors.add('Código de separar estoque deve ser maior que zero');
    }

    return errors;
  }

  @override
  String toString() {
    return '''
      SaveSeparationCartParams(
        codEmpresa: $codEmpresa,
        codCarrinhoPercurso: $codCarrinhoPercurso,
        itemCarrinhoPercurso: $itemCarrinhoPercurso,
        codSepararEstoque: $codSepararEstoque
      )''';
  }
}
