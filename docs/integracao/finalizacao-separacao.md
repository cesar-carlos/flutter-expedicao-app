# F12 do documento de separação

A tela móvel salva o carrinho. O F12 do **documento** é uma operação
distinta, sem botão local. O caso de uso registrado `SaveSeparationUseCase`
valida a separação, o progresso e o único percurso SE aberto e envia
`separacao.finalizar` com `Session=socket.id`, `ResponseIn` e `Mutation`
com um único objeto. Os campos são `CodEmpresa`, `CodSepararEstoque`,
`CodCarrinhoPercurso`, `CodUsuario` (inteiros positivos) e `Operacao`
(UUID v4 por confirmação). O recibo e o primeiro aviso pós-commit
`separacao.finalizar.listen` acrescentam apenas `Situacao`, com valor
`SEPARADO`, `SEPARADO PARCIAL` ou `PENDENCIA ESTOQUE`.

A consulta `separar.progresso.consulta` retorna `ProcessoSeparacao` como
`S` ou `N`. O F12 manual exige `S`, `Situacao=SEPARANDO` no documento e
no progresso, a mesma origem e código de origem e percurso SE em
`EM SEPARACAO` sem encerramento. Um recibo de outra operação, inclusive
do mesmo usuário, não confirma o comando local.

Os repositórios de documento e de percurso de origem SE rejeitam
`insert` e `update` com essas três situações antes de acessar o socket.
O erro local `SEPARATION_FINALIZATION_REQUIRED` indica o comando
`separacao.finalizar`. O início em `SEPARANDO` e `EM SEPARACAO`
continua disponível.

O coletor bloqueia chamadas simultâneas para o mesmo documento.
Se perder a resposta, consulta `separacao.finalizar.recibo` com
`Where` em lista de pares `key` e `value` para `CodEmpresa` e
`CodSepararEstoque`. Exige `Data` com o recibo da operação e relê
documento e percurso. Um resultado vazio não confirma a operação.
O fechamento automático com QE e os documentos legados continuam
visíveis pelas consultas normais, mesmo sem recibo. Não há reenvio
automático, compensação ou fechamento por CRUD.

## Fechamento após salvar ou cancelar o último carrinho

Na [revisão do carrinho](pendencias-carrinho.md#versão-estável-agrupamento-e-mudanças-de-qe),
o móvel relê o documento, o percurso exato e o recibo entre as consultas
de versão, inclusive após recuperar uma resposta perdida. Também processa
os avisos da própria sessão e das demais. A partir da V26,
quando o último carrinho encerra a separação, o servidor registra o autor
e gera o UUID do fechamento automático. O móvel não gera um segundo F12
nem atribui o fechamento ao operador local. Ao salvar ou cancelar, exige
o recibo V26 se o documento fechar, mesmo sem aviso de F12. Sem recibo,
aceita o par aberto ou, na consulta de histórico, um fechamento coerente
já conhecido como encerrado antes da reconexão.
Se um aviso de F12 chegar antes ou durante a leitura do mesmo documento
e percurso, o recibo deve corresponder à operação, ao autor e à situação
anunciados. A resposta local e o eco do carrinho aguardam o resultado
da leitura mais recente. O cancelamento atualiza itens e carrinhos
sem substituir o documento por uma consulta isolada.

Se a validação falhar, a tela informa se houve confirmação do carrinho
e orienta a recarregar a separação sem repetir a operação. Conferir
o estágio e as leituras físicas não basta para retirar esse aviso.
Um novo aviso pode disparar outra consulta, sem reenviar a gravação.

## Avisos, reconexão e avanço do percurso

Ao receber `separacao.finalizar.listen`, o coletor compara o recibo atual com o aviso,
confere empresa, documento, percurso, origem SE e situação e atualiza
lista e detalhe com a releitura. Em CP ou em `PENDENCIA ESTOQUE`,
o percurso deve manter a situação do recibo, mesmo com data e hora
preenchidas pelo servidor. Para o mesmo uso do carrinho, o salvamento
normalmente exige cadastro `SEPARADO`. Em CP com documento `SEPARADO`
ou `SEPARADO PARCIAL`, a armazenagem
exige cadastro `LIBERADO` para todos os estágios SE separados do percurso,
inclusive aquele só com QE. O cancelamento exige cadastro `LIBERADO`,
estágio `CANCELADA`, físicos CA, ausência das marcas e uma auditoria CP.
Em OB separado total ou parcialmente, aceita
também `EM CONFERENCIA`, `EM ANDAMENTO`, `EM PAUSA`, `CONFERIDO`,
`EM EMBALAGEM`, `EMBALANDO`, `EMBALADO`, `EM ENTREGA`, `ENTREGUE`
ou `FINALIZADA` no percurso sem alterar o documento. A recuperação após reconexão
relê os documentos da lista e do detalhe pelo percurso SE único, mesmo
quando nenhum aviso chegou. O coletor lê todas as páginas de percursos,
descarta apenas os de situação `CANCELADA` e exige um único percurso
restante. Situação desconhecida não equivale a cancelamento.
Se houve [uso posterior do carrinho](pendencias-carrinho.md#cronologia-do-carrinho),
o cadastro deve refletir o uso mais recente. O limite de 16 contextos em
memória vale apenas para avisos recentes.

Para confirmar a autoria de um salvamento ou cancelamento, consulte
[pendências de carrinho](pendencias-carrinho.md).
