# Pendências de salvar e cancelar por UUID

Antes de enviar o salvamento ou cancelamento SE, o coletor grava no Hive
uma pendência por servidor, operador, empresa e documento. A confirmação
vale apenas na sessão em que foi preparada. Se a conexão ou o operador
mudar antes da emissão, o coletor exige nova confirmação e apaga somente
a pendência que comprovadamente não chegou à emissão. A partir da tentativa
de emissão, uma resposta incerta exige releitura.

Após a [confirmação do perfil](sessao.md#reconexão-e-restauração), o coletor
revisa as pendências mesmo sem telas de separação abertas. A troca de
operador ou servidor invalida consultas e avisos anteriores.
Se a conexão mudar durante um envio ou uma releitura,
o coletor aguarda o término e consulta a pendência na sessão mais recente.

Antes de emitir `separacao.carrinho.salvar` ou `separacao.carrinho.cancelar`,
o coletor mede o pacote completo em UTF-8, incluindo o prefixo `42`, o nome
do evento e o envelope serializado como string JSON. Acima de 8 MiB,
interrompe antes de marcar o envio, sem dividir a operação ou deixar uma
tentativa incerta. Revise o carrinho antes de confirmar novamente.

## Precisão e conferência do estágio

Para salvar e cancelar, a quantidade recebida como texto decimal mantém
até 14 dígitos inteiros e quatro casas decimais. A soma e a comparação
usam inteiros escalados por 10.000. A foto local e a lista `Itens` do
salvamento usam texto com quatro casas. O cancelamento envia as versões
das marcas em `Quebras`. O [F12 do documento](finalizacao-separacao.md)
tem recibo próprio e não envia itens. Preserve o texto desde o SQL, pois
o coletor não consegue recuperar casas já arredondadas na origem.

### Cronologia do carrinho

Antes de uma nova confirmação, o estágio precisa ser o
[último uso](salvamento.md). Ao recuperar um estágio encerrado, o
[histórico](../../lib/domain/services/cart_stage_history.dart) pode comprovar
um uso SE ou CO posterior, inclusive com número de percurso menor.
O cadastro deve corresponder ao uso mais recente. Se o último estágio SE
estiver separado, o coletor consulta o progresso do documento desse estágio
e aplica as
[regras de cadastro e avanço do percurso](finalizacao-separacao.md#avisos-reconexão-e-avanço-do-percurso).

Mesmo sem reutilização, o encerramento deve ter horário válido e não pode
anteceder a abertura. Para cada uso intermediário, confira início e fim em ordem cronológica.
Quando o início de um uso coincidir com o fim do anterior, aceite somente
o item maior no mesmo percurso. Se os dois começaram no mesmo segundo,
o item menor precisa ter terminado naquele instante. Empate entre percursos,
encerramento ausente, sobreposição ou horário inválido mantêm o bloqueio.
Os itens e a auditoria continuam vinculados ao estágio original.

Para confirmar a ação local, o coletor compara item, produto, unidade,
quantidade exata, separador, situação esperada e a sessão da leitura
quando presente na foto. Fotos antigas sem `SessionId` continuam válidas.
No cancelamento, cada físico deve estar em CA e cada QE deve ter sido
removida. Divergências mantêm a pendência para nova consulta.

## Resolução do UUID e autoria

O coletor gera um UUID v4 em `Operacao` por confirmação de salvamento ou
cancelamento e persiste o identificador com `VersaoEdicao` e a foto antes
do envio. Para uma tentativa com UUID sem confirmação, primeiro chama
`separacao.carrinho.salvar.resolver` ou `separacao.carrinho.cancelar.resolver`
na sessão atual. Envia `Session=socket.id`, `ResponseIn` e uma única linha em
`Mutation` com `CodEmpresa`, `CodSepararEstoque`, `CodCarrinhoPercurso`,
`CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario` e `Operacao`. A resposta
repete essa identidade e acrescenta apenas `Aplicada` booleana. A comparação
do UUID ignora maiúsculas. Não há aviso de resolução.

Antes de reler o carrinho, o coletor grava a decisão na pendência do Hive
com a identidade, a ação e a versão original. Após outra queda, confere
esses campos e retoma as leituras na sessão atual sem repetir a resolução
já gravada. Uma decisão incompleta ou de outra tentativa mantém o bloqueio.

Sob a trava do comando, o servidor confirma a execução ou bloqueia
definitivamente a execução tardia daquele UUID. Com `Aplicada=true`, a
releitura precisa confirmar a ação, o autor e a foto original ou provar
a reabertura do salvamento por F6. Com `Aplicada=false`, outra sessão
pode ter encerrado o estágio, inclusive com o mesmo operador. O coletor
valida esse fechamento sem atribuir sucesso à tentativa local. Falta de
resposta, conflito de identidade ou resultado inválido da resolução
mantêm o bloqueio. Recibos já confirmados e pendências antigas sem UUID
seguem diretamente para a conferência dos dados.

Se a resolução imediata comprovar o UUID aplicado e a releitura for válida,
o coletor confirma a operação mesmo após perder a resposta original.
No cancelamento, data e hora da auditoria CP devem coincidir com o estágio,
inclusive para o próprio operador.

## Versão estável, agrupamento e mudanças de QE

O [mesmo fluxo](../../lib/data/datasources/pending_cart_store.dart) verifica
o recibo direto e a decisão recuperada. Um recibo válido dispensa o
resolvedor. Depois de persistir a confirmação ou a decisão, o coletor faz
a [revisão do carrinho](../../lib/data/services/pending_cart_review.dart).

1. Consulte `separacao.carrinho.edicao` com as cinco chaves do estágio
   e `Recuperacao=S`. Exija uma linha que repita os seis campos e acrescente
   `VersaoEdicao` com 64 dígitos hexadecimais maiúsculos.
2. Releia histórico, cadastro, todas as páginas das leituras, auditoria,
   progresso, documento, percurso original e [recibo de fechamento](finalizacao-separacao.md#fechamento-após-salvar-ou-cancelar-o-último-carrinho).
   Descarte os dados anteriores à primeira consulta de versão.
3. Repita a consulta do passo 1. As duas versões devem coincidir entre si.
   Elas podem diferir da versão enviada antes da alteração. Mantenha a
   pendência se a consulta falhar, a sessão mudar ou as versões divergirem.
   Se o ERP cancelar
   durante a revisão, inclusive na última consulta, siga a
   [verificação do cancelamento integral](cancelamento-erp.md#cancelamento-definitivo-e-pendências).

O servidor verifica as marcas QE, as ocorrências e a demanda inclusive
com outro carrinho aberto. A [prova de F6](reabertura.md#como-comprovar-a-reabertura)
usa `VersaoAnterior` e `CodUsuario` em consulta separada.

Com `Aplicada=false`, a revisão admite inclusão, correção ou retirada remota
de QE. Em estágio aberto, uma foto alterada exige versão nova e estável.
Duas marcas do mesmo produto e unidade são válidas se cada uma tiver
`Item` próprio e apontar para uma linha de demanda distinta em
`ItemSolicitadoQE`. As duas leituras precisam confirmar os mesmos vínculos.
Mesmo uma única marca exige vínculo. Marca repetida, demanda repetida,
vínculo ausente ou mudança de autor na mesma marca mantêm a pendência.
O servidor confere o separador com o último registro da ocorrência.
Essa regra de revisão não autoriza gravar
uma falta com demanda ambígua nem altera o contrato da lixeira.

Os avisos `conferencia.carrinho.agrupar.listen` e
`conferencia.carrinho.desagrupar.listen` acionam a revisão das pendências
das origens e do destino na empresa e sessão do operador, inclusive entre
telas. Antes de aguardar a sessão, marcar as revisões em curso dos carrinhos
afetados para nova leitura, inclusive na reconexão. Para CO em AGRUPADO ou
CONFERIDO, o cadastro e o estágio devem estar ativos, com `VinculoCOValido=S`
e vínculos estáveis nas duas leituras. AGRUPADO exige cadastro LIBERADO,
`CarrinhoAgrupador=N` e destino inteiro positivo distinto do próprio carrinho.
CONFERIDO exige cadastro CONFERIDO e ausência de destino como origem.
Um destino pode continuar recebendo outras origens após um desagrupamento.
Um código de destino malformado invalida a prova.

O servidor compara o saldo físico gravado com a soma exata de SP e FN
de todos os estágios válidos do documento. Divergência mantém a pendência.
Os [avisos de QE](falta-estoque.md#avisos-de-outras-sessões) iniciam a
revisão por documento, com deduplicação por geração de conexão.
A decisão continua dependendo do UUID de fechamento e das provas atuais.

## Quando liberar nova confirmação

A recuperação nunca reenvia o fechamento. Se o estágio continuar aberto,
aguarde a revisão e recarregue o carrinho antes de confirmar de novo.

| Resultado do envio inicial de salvar ou cancelar | Tratamento |
| --- | --- |
| Interrompido antes da emissão | Remover apenas a tentativa que não saiu do coletor. |
| Recusa identificada com `50090`, `50091`, `50092`, `INVALID_PAYLOAD` ou `NOT_FOUND` | Retirar a tentativa recusada e conferir os dados atuais antes de outra confirmação. |
| Perda de resposta ou recibo incompatível | Preservar a tentativa e resolver o UUID. Um erro sem [identificação do pedido](../socket.md#canais-e-envelopes) também deixa o resultado incerto. |
| Recibo válido, mas releitura incompleta | Manter a confirmação e retomar somente as consultas. |

A lista de recusas vale para a gravação inicial do carrinho. Um erro
do resolvedor ou da releitura mantém a pendência. `CART_PENDING` impede novo fechamento,
bipagem, exclusão física e registro, correção ou exclusão de QE no mesmo
documento. Uma edição em curso também impede o fechamento concorrente.
Os dados ficam no dispositivo e não sobrevivem à limpeza do armazenamento
local.
