# Salvamento transacional

**Implante o servidor com o evento de salvamento antes do coletor.**
A implementação é posterior à 1.1.40. Confira `expedicao-server/docs/socket/salvamento-carrinho.md`
no servidor e os [requisitos de fechamento e resolução por UUID](requisitos.md).
O coletor não volta às gravações individuais em caso de erro.

O [repositório](../../lib/data/repositories/cart_save_repository.dart) envia
uma única mutação em `separacao.carrinho.salvar` com `CodEmpresa`,
`CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`,
`ItemCarrinhoPercurso`, `CodUsuario`, `Operacao`, `VersaoEdicao` e `Itens`. A lista inclui todas as
páginas de SP e QE, sem CA. Cada registro contém `Item` da leitura ou
marca, `CodProduto`, `Situacao` e `Quantidade` positiva em texto decimal
com quatro casas. Os itens do estágio e das leituras têm cinco dígitos.

O [caso de uso](../../lib/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart)
verifica se o físico mais a falta excede o solicitado. Uma pendência de
falta bloqueia o fechamento. O estágio pode conter apenas QE. Na mesma
transação, o servidor converte SP em FN, preserva QE e atualiza o cadastro
e o estágio. Cabe ao servidor decidir a geração de conferência.

No picking e na lista de carrinhos, o coletor carrega todas as páginas
antes da confirmação. O diálogo mostra quantas leituras físicas e marcas
de falta serão enviadas. Se outra sessão alterar os itens durante a
confirmação, o pedido conserva a lista original. Em `50092`, releia os
dados e peça nova confirmação.

Antes de salvar ou cancelar o carrinho inteiro, o coletor consulta o
[histórico de uso](../../lib/domain/services/cart_stage_history.dart) por empresa
e carrinho, incluindo outros documentos e estágios encerrados. O último uso
é definido pela data e hora de início. Em empate no mesmo percurso, prevalece
o maior item de cinco dígitos. O coletor repete a consulta uma vez se não
identificar o estágio selecionado. Persistindo empate entre percursos no
último horário, outro uso aberto, dados inválidos ou vínculo divergente,
interrompa a operação e confira o histórico. A reabertura por F6 é do desktop.

O recibo único deve repetir as cinco chaves do carrinho, `CodUsuario` e
`Operacao` e indicar `Situacao=SEPARADO`. Mesmo com recibo, a confirmação
depende da [revisão entre duas consultas de versão](pendencias-carrinho.md#versão-estável-agrupamento-e-mudanças-de-qe).
O aviso `separacao.carrinho.salvar.listen` dispara a releitura em todas
as sessões. O documento pode continuar aberto após o salvamento do estágio.

| Retorno | Verificação |
| --- | --- |
| 50090 | Operador, vínculo, destino e situação do documento ou percurso |
| 50091 | Demanda, físicos e faltas do documento |
| 50092 | Histórico e itens alterados. Reabrir e confirmar novamente |
| Sem resposta ou recibo divergente | [Revisão da pendência por UUID](pendencias-carrinho.md) |

Para o último carrinho, confira o [fechamento do documento](finalizacao-separacao.md).
