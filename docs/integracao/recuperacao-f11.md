# Recuperação pelo F11 do desktop

O mobile observa `separacao.carrinho.recuperar.listen` e
`separacao.carrinho.recuperar.itens.listen`. Valida o recibo com origem e
destino, descarta repetições do UUID e usa a mesma atualização do F7 e F8
para reler carrinhos, itens e saldos do documento, inclusive nos outros
setores. O aviso contém o resultado histórico da operação. A tela usa as
leituras atuais do servidor.

## Como interpretar a consulta de bloqueios

Em `separacao.carrinho.recuperar.bloqueios`, envie `Session`, `ResponseIn`
e `Where` apenas com `CodEmpresa` e `CodSepararEstoque`. Confira a
[identificação da resposta](../socket.md#canais-e-envelopes). Exija uma
linha em `Data` com exatamente as duas chaves, `FechamentoBloqueado`
booleano e `CarrinhosBloqueados` em ordem estritamente crescente, sem
duplicatas. Todos os códigos devem ser inteiros de 1 a 2147483647.

| FechamentoBloqueado | CarrinhosBloqueados | Efeito do F11 |
| --- | --- | --- |
| `false` | `[]` | Nenhum bloqueio por sobra. |
| `false` | `[61]` | Uma sobra de outro documento protege o carrinho 61. O fechamento deste documento continua disponível. |
| `true` | `[61, 63]` | Bloquear o fechamento do documento e a edição dos carrinhos 61 e 63. Os demais continuam disponíveis. |
| `true` | `[]` | Resposta incoerente. Consultar novamente antes de editar ou fechar. |

`Data: []` indica ausência do documento. Uma resposta ausente, inválida
ou divergente impede editar ou fechar até nova consulta válida. O
coletor preserva F5 (textos), consultas e resolução de pendências por UUID.

## Quando reconsultar

Ao entrar na edição do carrinho, voltar ao aplicativo, reconectar, receber F11 ou consultar
novamente, o aplicativo confere as sobras. Repete a consulta antes de
abrir, editar, registrar ou corrigir falta, salvar, cancelar ou fechar.
Quando a leitura física só identifica o estágio e há carrinhos bloqueados,
confere empresa, documento, origem SE, percurso e estágio antes de decidir.
Apenas o indicador de fechamento impede o F12 do documento por esse motivo.

Antes de abrir, `separacao.carrinho.contexto` também verifica o carrinho
físico na empresa, inclusive se ele ainda não aparece na lista do documento.
Se houver sobra pendente, o servidor recusa a consulta com `[50092]`.
O coletor interrompe a abertura e exige nova consulta após a ciência no desktop.

A decisão de adiar a revisão quando `PodeRevisar=false` cabe ao desktop.
A ciência também ocorre no desktop e não emite aviso. Após a revisão, toque em
**Consultar novamente**. A liberação exige também as validações do operador e
do cancelamento pelo ERP. O mobile não executa o F11 nem reenvia gravações.
