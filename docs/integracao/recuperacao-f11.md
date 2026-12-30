# Recuperação pelo F11 do desktop

O mobile observa `separacao.carrinho.recuperar.listen` e
`separacao.carrinho.recuperar.itens.listen`. Valida o recibo com origem e
destino, descarta repetições do UUID e usa a mesma atualização do F7 e F8
para reler carrinhos, itens e saldos do documento, inclusive nos outros
setores. O aviso contém o resultado histórico da operação. A tela usa as
leituras atuais do servidor.

O servidor precisa oferecer `separacao.carrinho.recuperar.bloqueios`.
A consulta envia `Session`, `ResponseIn` e `Where` com `CodEmpresa` e
`CodSepararEstoque` inteiros positivos. Exige uma linha em `Data` com as
mesmas chaves, `FechamentoBloqueado` booleano e `CarrinhosBloqueados` em
ordem estritamente crescente, sem duplicatas. Todos os códigos devem ser
inteiros de 1 a 2147483647. Com fechamento bloqueado a lista deve ter ao
menos um carrinho. Com fechamento livre ela pode incluir carrinhos com
sobras de outro documento. Resposta ausente, inválida ou divergente
suspende a edição afetada até nova consulta válida. Confira também a
[identificação da resposta](../socket.md#canais-e-envelopes).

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
Com uma consulta de bloqueios válida, os
demais carrinhos continuam disponíveis. Se a consulta falhar, preserva
F5 (textos), consultas e resolução de UUID, mas exige nova leitura válida
antes de editar carrinhos ou concluir o documento.

A ciência ocorre no desktop e não emite aviso. Após a revisão, toque em
**Consultar novamente**. A liberação exige também as validações do operador e
do cancelamento pelo ERP. O mobile não executa o F11 nem reenvia gravações.
