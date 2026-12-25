# F7 e F8 por setor em outro coletor

O desktop executa as duas ações e consulta os recibos por UUID em caso
de perda de resposta. O móvel acompanha os avisos após o commit e não
envia comandos de lote nem consulta os recibos do emissor.

| Ação | Canal recebido | Contagem de linhas |
| --- | --- | --- |
| F7 adiciona os saldos positivos permitidos como SP | `separacao.carrinho.separarTudo.listen` | `ItensAdicionados` |
| F8 remove todas as SP permitidas do estágio exato | `separacao.carrinho.reconferirTudo.listen` | `ItensRemovidos` |

O servidor resolve o setor do operador do processo por empresa em
`CaixaOperador`. Só há restrição entre setores positivos diferentes.
Setor nulo ou zero de qualquer lado permite a operação. O F8 preserva
QE, CA, outros setores restritos e outros estágios. O estágio permanece
aberto. O desktop consulta a versão de edição antes de montar a lista.
O F8 exige `VersaoEdicao` e o F7 admite comandos legados sem versão.

O aviso exige `Session`, `ResponseIn` e uma única linha em `Mutation` com
`CodEmpresa`, `CodSepararEstoque`, `CodCarrinhoPercurso`, `CodCarrinho`,
`ItemCarrinhoPercurso` (cinco dígitos, diferente de 00000), `CodUsuario`,
`Operacao` (UUID v4) e a contagem inteira positiva do canal.
Não inclui `Situacao`, `Itens` ou `VersaoEdicao`.

## Recarga das telas e proteção da edição

O móvel deduplica por ação, empresa e operação. O aviso invalida o saldo
antes da consulta do documento, inclusive se vier de outro setor ou de
outro carrinho da mesma separação. O detalhe relê itens e carrinhos.
A bipagem mantém o carrinho selecionado e só libera a edição após reler
seu estágio e os itens. A lista de produtos separados relê as leituras
do carrinho afetado. Um aviso durante a carga exige nova leitura.
A contagem do aviso não altera quantidades locais. Avisos de F6, F7,
F8, salvamento ou cancelamento disparam a revisão da pendência do
documento, se houver. Avisos durante uma revisão invalidam a leitura
em curso e são agrupados para nova consulta. Isso também vale para o
eco da própria gravação. Na reconexão, a recuperação abrange todas as
pendências do operador e servidor atuais, mesmo sem aviso. Nenhuma
dessas consultas reenvia a mutação.

A validação do código de barras e o aviso de setor concluído incluem
produtos com setor zero ou nulo. Operadores sem setor não recebem aviso
de conclusão de um setor específico. Na sincronização do detalhe, itens
e carrinhos são publicados juntos. Uma consulta superada é descartada e
uma falha mostra a opção de recarregar a separação.

A lixeira recusa confirmações da lista anterior. Antes de excluir uma SP,
o coletor compara a leitura escolhida com a linha atual, incluindo estágio,
produto, unidade, quantidade exata, separador, sessão, data e hora. O
servidor repete a comparação na transação de exclusão. A [migração de numeração](requisitos.md) reserva
os números de SP e QE removidas. A geração de novos números também
consulta as marcas de quebra registradas no histórico de faltas.

## Pendências após o lote

Em estágio aberto, o coletor relê todas as páginas entre duas consultas
da mesma versão atual, mesmo quando as leituras coincidem com a pendência
versionada. Inclusões ou remoções de SP exigem versão diferente da enviada.
Pendências legadas sem versão exigem coincidência das leituras ativas.

Se outra sessão salvar ou cancelar o estágio após F7/F8, o coletor pode
encerrar a pendência versionada sem confirmação e sem atribuir sucesso
local. Valida documento e percurso, confere as leituras finais e relê
histórico, cadastro e auditoria. No cancelamento, autor, data e hora da
auditoria devem coincidir com o encerramento. Divergências nas leituras
mantidas, versões instáveis ou evidências incompletas mantêm o bloqueio.
Não há reenvio automático.

As listas completas usam `allRows()` com ordenação estável e páginas de 200.
Na lista de produtos separados, apenas SP e FN de estágio não cancelado
somam quantidade física. O total geral e o de cada separador usam inteiros
escalados e preservam quatro casas decimais. CA e QE continuam visíveis no histórico. O saldo
do documento depende da consulta do servidor que exclui estágios cancelados.
