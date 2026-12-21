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
[contrato de cancelamento](../socket.md#cancelamento-de-qe-e-do-carrinho)
para versões, recibos e tratamento de conflitos.

## Consulta de itens por setor

`hasItemsForUserSector` procura primeiro itens do setor e depois itens sem
setor, em páginas de 20 ordenadas por item e produto. Encerra a busca ao
encontrar `quantidadeSeparacao < quantidade`. Se a consulta falhar, registra
um aviso e permite continuar a verificação de entrada.

Essa consulta preliminar compara apenas as quantidades físicas e solicitadas.
O [saldo do picking](picking-implementation-analysis.md) também desconta a
falta. O [fluxo de Próxima Separação](../proxima_separacao/regras_negocio_e_implementacao.md)
usa os indicadores do setor e os carrinhos abertos.

## Testes

- [Permissões e consulta por setor](../../test/domain/services/cart_validation_service_test.dart)
- [Autoria, estágio e concorrência](../../test/domain/usecases/cancel_cart/cancel_cart_usecase_test.dart)
