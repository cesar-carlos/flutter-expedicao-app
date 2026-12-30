/// Apenas respostas diretas ecoam a identidade do pedido. Avisos usam o próprio contrato.
Map<String, dynamic> responseIdentifiers(Map request) => {
  'Session': request['Session'],
  'ResponseIn': request['ResponseIn'],
};
