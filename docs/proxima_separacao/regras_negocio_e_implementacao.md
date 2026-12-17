# Próxima Separação

O botão **Próxima Separação** tenta retomar primeiro um documento do
operador. O [coordenador](../../lib/presentation/coordinators/next_separation_coordinator.dart)
carrega a sessão e exige usuário do sistema, empresa, operador e setor
com códigos positivos. Sem setor válido, a busca termina antes de atribuir
um documento. A abertura manual pela lista tem regras próprias de vínculo.

## Escolha do documento

O [repositório](../../lib/data/repositories/next_separation_repository_impl.dart)
envia uma única mutação `separar.usuario.setor.proxima` por solicitação.
O envelope leva `Session` da conexão, `ResponseIn` exclusivo e `Mutation`
com um objeto contendo `CodEmpresa`, `CodUsuario`, `CodSetorEstoque` e
`EstacaoSeparacao` de 1 a 30 caracteres.

O servidor retoma pendências próprias antes de atribuir outro documento.
Ele verifica a cobertura por linha, incluindo faltas válidas, e todos os
carrinhos usados pelo operador. A escolha e a gravação ocorrem na mesma
transação, por valor de prioridade crescente (999 se ausente) e depois
por código da separação crescente.

O recibo repete os três códigos do solicitante. `NOVA` e `RETOMADA` exigem
`CodSepararEstoque` positivo. `VAZIA` exige o campo nulo. Antes de navegar,
o coletor relê o documento único em `AGUARDANDO` ou `SEPARANDO`, confirma o
vínculo e confere a sessão. Se a resposta se perder, o operador deve tocar
novamente em **Próxima Separação** para consultar a fila e retomar a atribuição.
O coletor não repete a mutação automaticamente nem tenta inserir o vínculo.

## Abertura manual e inclusão de carrinho

Para operadores com setor, o coletor consulta `separar.usuario.setor.consulta`
por empresa, documento e setor. Exige uma única linha e compara o responsável
com o operador da sessão. A lista geral de usuários do documento pode incluir
colegas de outros setores. A abertura manual sem setor segue o fluxo administrativo.

Em [Itens da separação](../../lib/ui/screens/separation_items_screen.dart),
a inclusão exige uma nova consulta do documento e situação `AGUARDANDO`
ou `SEPARANDO`. Para o operador com setor, o fluxo verifica o vínculo e a
[conclusão do setor](../../lib/domain/usecases/check_separation_user_sector_completion/check_separation_user_sector_completion_usecase.dart).
A conclusão exige `UsuarioConcluiuSetor` e `SetorCoberto` iguais a `S`.
Um carrinho aberto do operador ainda conta como trabalho pendente.
`QuantidadeItensFaltaEstoqueSetor` e `QuantidadeItensFaltaEstoque` informam
as faltas do setor e do documento. O coletor não decide pela soma dos totais.
Vínculo ausente, duplicado ou divergente e indicadores inválidos bloqueiam a inclusão até nova consulta.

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
