# Acesso ao carrinho e autoria das faltas

O [CartValidationService](../../lib/domain/services/cart_validation_service.dart)
verifica o operador da sessão e o usuário que iniciou o estágio
(`codUsuarioInicio`). Sem identificação do operador, o acesso é recusado.
Para agir em carrinho de outro usuário, cada ação exige sua própria permissão.

| Ação | Permissão para outro usuário |
| --- | --- |
| Separar ou editar | `editaCarrinhoOutroUsuario` |
| Salvar | `salvaCarrinhoOutroUsuario` |
| Cancelar o carrinho | `excluiCarrinhoOutroUsuario` |

## Limites da autorização

A permissão de excluir carrinho alheio cobre o estágio e as leituras
físicas. **Cada falta só pode ser cancelada pelo autor da marca QE.**
Isso vale para o dono do carrinho e para supervisores. Uma única QE alheia
impede o cancelamento integral. O coletor envia o código do operador e o
servidor verifica as permissões.

O [caso de uso de cancelamento](../../lib/domain/usecases/cancel_cart/cancel_cart_usecase.dart)
exige estágio de separação aberto e verifica as pendências de falta no
documento. A lixeira individual confirma uma marca. O cancelamento integral
confirma o conjunto inteiro, inclusive quando vazio. Consulte o
[contrato de cancelamento](../integracao/cancelamento-carrinho.md)
para versões, recibos e tratamento de conflitos.

## Consulta de itens por setor

Para setor positivo, `hasItemsForUserSector` busca primeiro o setor do
operador junto com zero e depois os itens com setor nulo. Com código zero
consulta todos os setores. Lê páginas de 20 em ordem de item e produto.
Uma falha nessa consulta preliminar gera aviso e permite seguir para as
demais verificações de acesso.

A consulta encerra ao encontrar `exactPhysical < physicalTarget`. A
[meta física](../../lib/domain/models/separate_item_consultation_model.dart)
já desconta a falta da quantidade solicitada. Para a edição de leituras
existentes, `hasEditableScans` procura SP ou QE do estágio SE em separação,
com as chaves do carrinho e setor compatíveis. Para o cálculo completo veja
[saldo do picking](picking-implementation-analysis.md#saldo-e-avanço).
A [fila automática](../proxima_separacao/regras_negocio_e_implementacao.md)
usa os indicadores do setor e os carrinhos abertos.

## Testes

- [Permissões e consulta por setor](../../test/domain/services/cart_validation_service_test.dart)
- [Autoria, estágio e concorrência](../../test/domain/usecases/cancel_cart/cancel_cart_usecase_test.dart)
