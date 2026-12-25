# Conferência em outro coletor

## F12 do documento de conferência

O móvel acompanha o F12 pelas telas de separação. O fechamento é
exclusivo de `conferencia.finalizar`, comando que o móvel não envia.
Os repositórios de documento de conferência e de percurso rejeitam
`insert` e `update` com situação `CONFERIDO` antes de acessar o socket,
com o erro `CONFERENCE_FINALIZATION_REQUIRED`.

O primeiro commit emite `conferencia.finalizar.listen` com a sessão
do socket de origem, `ResponseIn` e um único objeto em `Mutation`.
O objeto contém exatamente `CodEmpresa`, `CodConferir`,
`CodSepararEstoque`, `CodCarrinhoPercurso` e `CodUsuario` inteiros
positivos, `Operacao` UUID v4 e `Situacao=CONFERIDO`. O coletor
deduplica os avisos por empresa e operação.

Antes de atualizar a tela, o coletor consulta `conferir.consulta` e
`carrinho.percurso.select` por empresa e código de cada registro.
Exige um resultado de cada, com origem `SE`, `CodOrigem=CodSepararEstoque`
e o mesmo percurso do recibo. Para reconhecer o fechamento, a conferência
deve estar em `CONFERIDO`. Na primeira leitura e após reconexão, o percurso
pode estar em `CONFERIDO`, `EM EMBALAGEM`, `EMBALANDO`, `EMBALADO`,
`EM ENTREGA`, `ENTREGUE` ou `FINALIZADA`. O coletor preserva esse avanço e relê
`separar.consulta` pela chave da separação. A lista recebe a situação
real da separação e o detalhe correspondente recarrega itens e carrinhos.
O aviso de documento não contém uma mudança de estágio.

Ao reconectar ou reativar a escuta, o móvel revalida em sequência
até 16 contextos recentes mantidos em memória para o usuário.
Nessa recuperação também aceita ambos abertos (`EM CONFERENCIA` ou
`EM ANDAMENTO`) com percurso sem data ou hora de finalização. Descarta
respostas da conexão anterior. Se faltar um registro ou houver estados
incompatíveis, registra a falha e permite nova leitura em outro aviso,
sem repetir a mutação. A recuperação não reconstrói avisos nunca
recebidos nem persiste após encerrar o aplicativo.

A geração de conferência pelo banco ao finalizar uma separação não emite
`conferir.insert.listen` ou `conferir.item.insert.listen`. Também não há
`conferir.consulta.listen` periódico. Atualize a lista com uma consulta
explícita, sem repetir a inclusão.

## F10 e cancelamento de conferência em outro coletor

O app móvel ainda não executa o F10, o F12 ou o cancelamento de
conferência. O cancelamento local de carrinho é exclusivo da separação
(SE). A tela de conferência está em desenvolvimento.

Após o commit do F10, `conferencia.carrinho.salvar.listen` informa a
`Session`, o `ResponseIn` e um único recibo em `Mutation`. Com uma tela
de carrinho inscrita, o coletor valida a identidade, `CodUsuario`,
`Operacao` (UUID v4), `Situacao=CONFERIDO` e `ItensFinalizados` positivo.

Após o cancelamento, `conferencia.carrinho.cancelar.listen` segue o
mesmo envelope e identifica o mesmo estágio de conferência. O recibo
exige `Situacao=CANCELADA` e `ItensCancelados` inteiro não negativo
no lugar de `ItensFinalizados`. Zero é válido para carrinho vazio.
Nenhum dos dois recibos inclui `Itens`. O coletor descarta avisos
duplicados por ação, empresa e operação.

O coletor relê o estágio por empresa, percurso e `ItemCarrinhoPercurso`
do CO. Só publica o modelo consultado se a chave, a origem CO,
`CodOrigem=CodConferir`, o carrinho e a situação coincidirem. Não usa
`CodConferir` para consultar uma separação. Se a releitura falhar ou
divergir, um novo aviso pode provocar outra consulta. O app não reenvia
o comando nem grava por CRUD. O aviso não comprova por si só a situação
do cadastro e de cada leitura para finalizar a conferência.
