# Próxima Separação

O botão **Próxima Separação** tenta retomar primeiro um documento do
operador. O [coordenador](../../lib/presentation/coordinators/next_separation_coordinator.dart)
carrega a sessão e exige usuário do sistema, empresa, operador e setor
com códigos positivos. Sem setor válido, a busca termina antes de atribuir
um documento. A abertura manual pela lista tem regras próprias de vínculo.

## Escolha do documento

O [caso de uso](../../lib/domain/usecases/next_separation_user/next_separation_user_usecase.dart)
consulta `separar.usuario.setor.consulta` em páginas de 20 linhas, por empresa
e setor. As duas buscas excluem `CANCELADA`, `SEPARADO`, `EM PAUSA` e
`BLOQUEADA`. A ordem crescente é empresa, prioridade e código da separação.

| Ordem | Filtro de usuário no servidor | Critério aplicado no coletor |
| --- | --- | --- |
| 1. Retomar | `CodUsuario` do operador | Quantidade de itens do setor maior que a separada **ou** `CarrinhosAbertosUsuario = 'S'` |
| 2. Atribuir | `CodUsuario IS NULL` | Quantidade de itens do setor maior que a separada |

O coletor compara `QuantidadeItensSetor` e `QuantidadeItensSeparacaoSetor`
em memória. O servidor não aceita a comparação entre essas colunas no
operador `>` do filtro. Uma página cheia sem pendências pode ter continuação.
Em caso de erro de consulta, o fluxo propaga a falha e mantém a paginação.

Para uma nova atribuição, o coletor tenta até três candidatas distintas por
busca. A chave reúne empresa, setor e separação. Uma candidata já tentada
não consome outra tentativa. Se uma página trouxer apenas candidatas
repetidas, a busca para. Se nenhuma atribuição funcionar, a mensagem
inclui a causa disponível e o número de tentativas.

Antes de navegar, o coordenador confere se a separação retornada pertence
ao operador e busca o documento completo. A tela abre somente com
`NextSeparationReady`. Ausência de candidata, falha de atribuição e falha
na consulta do documento têm resultados distintos.

## Abertura manual e inclusão de carrinho

Para um operador com setor, o [controle de vínculo](../../lib/domain/usecases/resolve_separation_user_link/resolve_separation_user_link_usecase.dart)
procura o código do operador em `codUsuariosSeparacao`. Quando essa lista
está vazia, consulta o vínculo por empresa, separação, setor e usuário.
A abertura manual sem setor segue o fluxo administrativo.

Em [Itens da separação](../../lib/ui/screens/separation_items_screen.dart),
a inclusão exige uma nova consulta do documento e situação `AGUARDANDO`
ou `SEPARANDO`. Para o operador com setor, o fluxo verifica o vínculo e a
[conclusão do setor](../../lib/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_usecase.dart).
Um carrinho aberto do operador ainda conta como trabalho pendente.
Uma consulta sem linhas, isoladamente, não comprova conclusão.

Para a [abertura transacional](../socket.md#abertura-transacional), o
coletor relê o cadastro e exige carrinho ativo e livre, documento em
`SEPARANDO` e um único percurso `SE` em `EM SEPARACAO` na empresa e no
documento selecionados. O percurso deve corresponder ao consultado ou
iniciado. Em início concorrente, atualize a separação antes de prosseguir.

O servidor reserva o carrinho e cria o estágio em uma operação versionada.
Se a resposta se perder, confira o uso atual antes de qualquer nova inclusão.
A tela só entra automaticamente no estágio confirmado pelo recibo e pela
releitura, com o mesmo operador e o mesmo item do percurso. Para editar, salvar ou cancelar, consulte as
[permissões do carrinho e a autoria das faltas](../separacao/cart-validation-service.md).

## Teste de regressão

```text
flutter test test/domain/usecases/next_separation_user/next_separation_user_usecase_test.dart
```
