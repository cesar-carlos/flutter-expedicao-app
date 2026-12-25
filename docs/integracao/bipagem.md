# Bipagem individual

A bipagem individual usa exclusivamente `separacao.item.bipar`. O coletor valida
o estágio SE aberto e persiste no Hive a operação UUID v4 antes da emissão.
A lista `Mutation` contém uma linha com `CodEmpresa`, `CodSepararEstoque`,
`CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`,
`Operacao`, `CodProduto`, `CodUnidadeMedida` e `Quantidade` textual com quatro
casas decimais. O recibo repete a linha com o `Item` gerado pelo servidor.
O coletor aceita códigos positivos até 2147483647 e unidade de 1 a 6
caracteres sem espaços nas extremidades nem caracteres de controle. Uma
recusa explícita INVALID_PAYLOAD na emissão encerra a tentativa inválida.

## Recuperação de SP e F9

Consulte a [matriz de decisões e testes](../separacao/bipagem-f9.md) e o [procedimento para pendências bloqueadas](../separacao/bipagem-f9.md#pendência-sem-recuperação-automática).

| Situação | Como prosseguir |
| --- | --- |
| Envio sem decisão confirmada | Usar o canal original com sufixo `.resolver`, a mesma operação e os dados originais. Renovar `Session` e `ResponseIn` no envelope. Preservar o `SessionId` enviado no F9. |
| `Aplicada=true` | Conferir o estado atual. Outra estação pode ter removido a leitura ou corrigido a falta depois da gravação. |
| `Aplicada=false` | O servidor impede a execução tardia desse UUID. Reler os saldos antes de aceitar uma nova decisão do operador. |
| Decisão persistida e releitura incompleta | Manter a pendência e repetir apenas as consultas. Conferir a cobertura das marcas QE tanto para SP quanto para [F9](falta-estoque.md#gravação-sem-resposta). |
| Aviso de recuperação pendente | Conferir a separação e o item. Reconhecer o resultado em **Entendi**. |

**Integridade da bipagem.** Uma foto inválida permanece bloqueada em `pending_se_scans` para revisão.
O coletor confere a versão e a soma de verificação da foto e da decisão.
Pendências antigas válidas sem esses campos passam pelo resolvedor do UUID,
mesmo quando já têm decisão local. Nenhum desses caminhos repete a escrita.
Pendências com login divergente ou sem identificação do login original
permanecem bloqueadas para conferência. Não atribuir uma tentativa de versão
antiga ao login atual apenas pela coincidência do usuário do processo.

**Atualização entre coletores.** Os avisos remotos de inclusão SP e de atualização de saldo com a mesma
sessão e ResponseIn provocam uma única recarga por empresa e separação.
Após falha, o coletor tenta reler uma vez e guarda em memória a atualização
para a reconexão ou a próxima abertura da tela na mesma identidade.
As telas de itens, picking e produtos separados confirmam a recarga. Uma
leitura adiada, substituída ou com erro não confirma o saldo.

**Concorrência.** O F9 exige exclusividade na linha da demanda desde o início da operação
até a releitura. As bipagens da linha podem usar a fila enquanto não houver
F9 em curso. Uma ação incompatível exige nova confirmação do operador.
Os avisos de recuperação só podem ser apresentados e reconhecidos após
a baixa da pendência do mesmo UUID, inclusive se o aplicativo reiniciar
entre a gravação do aviso e a baixa.

**Conferência do saldo.** Na revisão SP, o coletor soma as leituras físicas
do estágio e consulta `separacao.falta.cobertura` pelo item solicitado e pelo
setor do operador atual. Para o produto único da bipagem, o servidor compara
o físico da demanda com a soma de SP e FN em todos os estágios válidos.
A consulta também verifica a autoria e o vínculo das marcas QE. Ela permanece
disponível com o F9 desligado. Instale o servidor atualizado antes do coletor.

O recibo SP ou a decisão do resolvedor fica no Hive até confirmar a linha
da demanda, o saldo e a leitura no estágio exato. Se a consulta falhar após
persistir a decisão, a recuperação repete somente a leitura. Antes de baixar
a pendência, o coletor aguarda a confirmação das grades abertas e do documento.
Na bipagem em andamento, o picking aplica o saldo exato da linha e mantém
na prévia apenas as próximas leituras da fila. Na reconexão, a grade é relida
por inteiro. Uma falha mantém o UUID e a decisão para nova consulta. O aviso distingue uma bipagem aplicada,
não aplicada, encerrada ou removida posteriormente.

Se faltar decisão após queda, reinício ou reconexão, `separacao.item.bipar.resolver`
recebe os mesmos dez campos na sessão atual do operador original. A decisão
`Aplicada` exige o item gerado ou, quando falsa, item nulo e bloqueio da
execução tardia. O coletor relê estágio, saldo e leituras. Falha de consulta
mantém a pendência isolada por servidor, empresa, operador e documento.
Uma leitura removida posteriormente não é recriada. A resolução não repete a
bipagem. Use uma versão do servidor que ofereça os comandos e os resolvers.

## Exclusão física e saldo

A exclusão física envia apenas `separacao.item.delete` com a leitura SP.
O servidor recalcula `QuantidadeSeparacao` sob trava na mesma transação.
O coletor relê a linha por empresa, documento, produto e unidade e confere
o item. A tela usa o saldo retornado pelo servidor, preservando na prévia
as leituras ainda na fila. O `SeparateItemRepositoryImpl` permite apenas
`separar.item.select`. Inserir, atualizar ou excluir a linha do pedido
falha com `READ_ONLY` antes de acessar o socket, inclusive para saldo zero.

Em falha ou timeout, confira o saldo e as leituras do estágio. Uma leitura
idêntica sem recibo não comprova sucesso. O aplicativo não repete a mutação
nem tenta compensá-la. O cancelamento integral usa o comando do carrinho.
Para QE, use o [cancelamento versionado](cancelamento-carrinho.md).

## Teste com servidor isolado

Os testes de integração usam uma linha já preparada no servidor isolado
de teste (empresa 1, separação 999999, item 00001, produto 1, unidade UN).
O destino padrão é `localhost:3001`. Use `--dart-define=TEST_SOCKET_PORT=<porta>`
para apontar para outra porta local e `--dart-define=TEST_SECTOR=<setor>`
para informar o setor cadastrado do usuário de teste (padrão zero). Reserve a linha para a suíte, sem
bipagens concorrentes. O teste do repositório usa o estágio SE 00001 do
percurso 1 aberto para o separador 1. Os cenários de bipagem do caso de
uso também usam 00005, 00011 e 00012. Os testes consultam o saldo após
inserir e excluir SP. A limpeza exclui apenas as leituras do próprio teste.
