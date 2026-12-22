# Próxima Separação

O botão **Próxima Separação** tenta retomar primeiro um documento do
operador. O [coordenador](../../lib/presentation/coordinators/next_separation_coordinator.dart)
carrega a sessão e exige usuário do sistema, empresa, operador e setor
com códigos positivos. Sem setor válido, a busca termina antes de atribuir
um documento. A abertura manual pela lista tem regras próprias de vínculo.

A fila automática exige `CodSetorEstoque` inteiro maior que zero. O botão
permanece visível com cadeado e desabilitado para setor nulo, zero ou
negativo. O toque não inicia a busca nem envia uma solicitação. Ao trocar
de operador, o botão acompanha a sessão e volta a ficar disponível com
setor positivo, conexão confirmada, credencial válida e sem busca em andamento.
Uma consulta da sessão anterior não bloqueia nem libera a consulta da nova
sessão. Se a conexão
estiver sendo restabelecida, o coletor confere novamente o operador, a empresa
e o setor antes de emitir. Um pedido antigo não acompanha a troca de sessão.

## Identidade e reconexão

O login HTTP solicita a credencial da fila com o cabeçalho `X-Fila: 1`.
O coletor mantém a chave em memória e envia no envelope `Operador` com
`Id` e `Mac`, vinculados ao socket, ao pedido e aos dados da atribuição.
O cadastro por QR confirma o login antes de salvar a sessão. Um QR de
outro operador, uma sessão inativa ou um vínculo divergente impede a operação.

Após queda de rede, toque novamente em **Próxima Separação**. A nova
assinatura usa a conexão atual. Após reinício do aplicativo ou servidor,
ou após 24 horas, saia e entre novamente para obter outra credencial.
A atribuição pendente permanece no servidor. Atualize servidor e coletor
juntos, incluindo a migração V44.

O [contrato de login](../socket.md#login-e-usuários) mantém uma conta
global com perfil de operação por empresa e usuário. A lista de separações
filtra a empresa confirmada na consulta, na paginação e nos avisos. O
login por senha com várias empresas exige o QR da empresa desejada.
Cadastros duplicados na mesma empresa exigem revisão.

A queda de conexão suspende a edição. Uma operação iniciada antes da
queda continua inválida após reconectar. O coletor relê o perfil do
operador por empresa e usuário, sem cache. Com credencial em memória,
a consulta exige confirmação de prova assinada. Sem a credencial, a
restauração e a reconexão também exigem consulta exata e a fila permanece
desabilitada. A recuperação de pendências por UUID continua disponível.
Restaurar uma sessão em disco só inicia essa recuperação após validar
o perfil. Falha de confirmação ou vínculo divergente encerra a sessão.
A reconexão não solicita nova atribuição.

A V44 recusa documentos que não podem iniciar por origem inválida, recibo de
finalização, percurso ambíguo ou encerrado, ausência de percurso em
`SEPARANDO` ou estágio ativo em `AGUARDANDO`. Uma pendência própria inválida
exige revisão. Para uma tarefa livre inválida, a fila procura outra elegível.

Antes de abrir a separação, o coletor exige uma leitura assinada em
`separar.usuario.setor.proxima.revalidar`. Somente a retomada do mesmo
documento pelo operador e setor atuais autoriza a abertura. Essa consulta
não reserva trabalho. A V43 rejeita início ou encerramento futuro segundo
o relógio do servidor. Após mudança de conexão, repetem-se apenas leituras.

Ao iniciar outro login, o coletor descarta imediatamente a credencial
anterior, mesmo se a nova senha for rejeitada. A atualização de perfil
envia apenas foto e eventual senha. O primeiro vínculo envia
o usuário e a empresa selecionada. Alterações concorrentes do cadastro
exigem releitura. A confirmação do perfil atual é obrigatória para liberar
as operações, mesmo com dados em disco.

Ao mudar endereço, porta ou protocolo, ou restaurar a configuração do servidor,
o coletor encerra a sessão e invalida os dados de usuário em cache. Faça novo
login no servidor de destino. Respostas anteriores do perfil, seleção de
operador e leitura do cadastro não podem restaurar a sessão antiga.

O coletor grava os dados do operador com a sessão inicialmente inativa.
Só confirma a sessão após a gravação do usuário e do indicador de login.
Se uma etapa falhar, descarta os dados parciais e cancela a credencial em
autenticação. Isso vale também para falha de confirmação do QR.

O coletor registra a prova de revogação assim que recebe a credencial e
ativa a chave em memória para confirmar o perfil antes de salvar a sessão. Se a gravação da
prova falhar, o login não ativa a credencial e tenta revogá-la. A chave
permanece só em memória. Uma reconexão preserva a credencial em uso ou
em autenticação. Após reiniciar o aplicativo, a recuperação envia as
provas antigas ao servidor correspondente. Somente HTTP 204 confirma a
revogação. Uma prova recusada com HTTP 400 permanece pendente para revisão.
O servidor atualizado aceita uma repetição se a primeira resposta se perdeu.
A validação de senha no perfil não substitui a credencial. Ao sair ou
trocar de operador, o coletor remove a chave local e envia uma prova
assinada para `POST /expedicao/login-app/fila/revogar`. Sem rede, guarda
somente a prova de revogação para o mesmo servidor e tenta entregá-la
ao reconectar ou autenticar. Se as preferências falharem, a prova fica
em arquivo privado por servidor e credencial. Se também falharem o arquivo
e a rede, só a memória permite tentar novamente durante a execução.
Até a entrega ou expiração, o servidor ainda
pode aceitar a credencial anterior. A revogação não desfaz uma atribuição
já aceita. Depois de alterar a senha ou o vínculo do usuário, entre
novamente para receber outra credencial. A cada consulta o coletor confere
a geração da sessão antes de emitir e antes de navegar, inclusive quando
o operador inicial volta ao coletor depois de outra pessoa.

Se a conexão mudar durante a releitura do documento e do setor, o coletor
descarta o resultado e repete as duas consultas uma vez. Sem conexão ou
com nova queda, bloqueia a abertura e aguarda ação explícita. A atribuição
não é reenviada. A V40 revalida o login sob a trava da fila e rejeita
estágios abertos com encerramento parcial ou percurso incompatível,
mesmo sem leituras. A V41 verifica também os carrinhos encerrados,
inclusive com saldo pendente. Sem evidência válida de salvamento,
o vínculo exige revisão. A V42 verifica o histórico do operador também
antes de uma nova atribuição sem vínculo. Uma candidata inconsistente é
ignorada. Se não houver outra elegível, a fila identifica o documento a
revisar.

A releitura do setor exige `SetorConsistente = S` e documento em
`AGUARDANDO` ou `SEPARANDO`. Um saldo inválido exige revisão. Um
carrinho aberto usado exclusivamente por outro operador não impede a
liberação de quem concluiu o próprio setor e salvou os próprios carrinhos.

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

Se chegar um aviso de emergência, a tela aguarda o término dos avisos e
revalida a sessão, o documento e o vínculo antes de abrir a separação.
Uma troca de operador impede a navegação. Se `UsuarioConcluiuSetor` já
estiver em `S`, o coletor informa a conclusão e aguarda novo toque. A retomada da tela repete somente
as consultas necessárias e mantém a solicitação original.

O servidor considera as leituras ativas do operador também nos carrinhos
abertos por colegas. Uma pendência própria sem vínculo elegível exige revisão.
Entre documentos livres, falta divergente ou saldo inválido impede a atribuição
daquela candidata. Se não restar outra elegível, o erro 50091 indica a
separação e o setor a revisar.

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

O servidor verifica a venda OB na escolha e na retomada. A compra CP
dispensa essa condição. Uma falta ativa exige produto, unidade, quantidade
e marca QE compatíveis com a ocorrência. Uma ocorrência legada sem número
de marca exige correspondência única.

Em `AGUARDANDO`, [separacao.iniciar](../socket.md#abertura-transacional) cria
ou recupera o percurso e inicia o documento em uma transação. Se a resposta
se perder, o coletor relê documento e percurso e aguarda nova ação antes de
abrir um carrinho. Não há reenvio automático nem atualização direta do cabeçalho.

Para a [abertura transacional](../socket.md#abertura-transacional), o
coletor relê o cadastro e exige carrinho ativo e livre, documento em
`SEPARANDO` e um único percurso `SE` em `EM SEPARACAO` na empresa e no
documento selecionados. O percurso deve corresponder ao consultado ou
iniciado. Em início concorrente, atualize a separação antes de prosseguir.

Após consultar a versão do carrinho, o coletor confere novamente a sessão
e o vínculo do setor. Dentro da transação, o servidor exige cadastro único
do operador na empresa e vínculo único do próprio operador para setor
positivo. Cadastro com setor nulo ou zero preserva a abertura administrativa.

O servidor reserva o carrinho e cria o estágio em uma operação versionada.
Se a resposta se perder, confira o uso atual antes de qualquer nova inclusão.
A tela só entra automaticamente no estágio confirmado pelo recibo e pela
releitura, com o mesmo operador e o mesmo item do percurso. Para editar, salvar ou cancelar, consulte as
[permissões do carrinho e a autoria das faltas](../separacao/cart-validation-service.md).

## Teste de regressão

```text
flutter test test/domain/usecases/next_separation_user/next_separation_user_usecase_test.dart
```
