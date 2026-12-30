# Bipagem individual

A bipagem individual usa exclusivamente `separacao.item.bipar`. O coletor valida
o estágio SE aberto, o operador e a sessão original antes de gravar.
Persiste no Hive a operação UUID v4 antes da emissão.
A lista `Mutation` contém uma linha com `CodEmpresa`, `CodSepararEstoque`,
`CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`,
`Operacao`, `CodProduto`, `CodUnidadeMedida` e `Quantidade` textual com quatro
casas decimais. O recibo repete a linha com o `Item` gerado pelo servidor.
O coletor aceita códigos positivos até 2147483647 e unidade de 1 a 6
caracteres sem espaços nas extremidades nem caracteres de controle. Uma
recusa explícita INVALID_PAYLOAD na emissão encerra a tentativa inválida.

## Recuperação de SP e F9

A [decisão por UUID e a atualização das grades](recuperacao-sp-f9.md)
são comuns às duas operações. O [F9](falta-estoque.md#gravação-sem-resposta)
tem regras próprias de setor e revisão.

Na SP, `separacao.item.bipar.resolver` recebe os dez campos originais.
A [resposta](../../lib/data/repositories/scan_command.dart) repete os dez
campos e acrescenta `Aplicada` e `Item`. Com `Aplicada=true`, o item gerado
tem cinco dígitos e difere de `00000`. Com `false`, o item deve ser nulo.
Uma foto inválida em `pending_se_scans` fica bloqueada para revisão.
Uma leitura removida depois da gravação nunca é recriada.

Na revisão, some os físicos do estágio e confira a leitura por sua chave
exata. Confira a [cobertura QE](recuperacao-sp-f9.md#cobertura-qe).
Para o produto único da bipagem, o servidor compara o físico da demanda
com a soma de SP e FN em todos os estágios válidos. O aviso distingue
bipagem aplicada, não aplicada, encerrada ou removida posteriormente.

## Atualização entre coletores

Os avisos `separacao.item.insert.listen` e `separar.item.consulta.update.listen`
com a mesma sessão e `ResponseIn` provocam uma recarga por empresa e separação.
Após falha, o coletor tenta reler uma vez e guarda em memória a atualização
para a reconexão ou a próxima abertura da tela na mesma identidade.
No picking, a prévia inclui só as próximas leituras da fila além do saldo
confirmado. Na reconexão, releia a grade inteira.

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
