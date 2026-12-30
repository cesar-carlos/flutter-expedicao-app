# Cancelamento de QE e do carrinho

Confira `expedicao-server/docs/socket/cancelamento-carrinho.md` no servidor e os [pré-requisitos atuais](requisitos.md).
A homologação em cópia da Copecal não comprova implantação em outras bases.
O cancelamento integral exige o evento transacional mesmo sem faltas.

Antes da confirmação, valide o estágio SE aberto e consulte todas as páginas
dos itens do carrinho. A presença de FN nesse estágio impede o envio (`50092`).
Para cada QE, procure as linhas da empresa e separação com o produto e a
unidade da marca. Quando houver mais de uma, consulte o contexto de correção
das linhas com falta igual à quantidade da marca. Exija um único vínculo
por `ItemMarca` e confira total, autoria, carrinho, percurso
e estágio. Só o autor pode cancelar a QE, inclusive quando o operador é
supervisor. Preserve a `VersaoQuebra` original com prefixo `0x` e 16 dígitos
hexadecimais.

| Ação | Gravação e conferência |
| --- | --- |
| **Produtos Separados → Cancelar falta** | Confirmar o total. Enviar uma marca persistida com sua versão em `separacao.item.delete`. Conferir o recibo e preservar o físico. |
| **Cancelar carrinho** | Mostrar produtos, marcas e totais. Enviar uma vez `separacao.carrinho.cancelar` com `CodEmpresa`, `CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`, `ItemCarrinhoPercurso`, `CodUsuario`, `Operacao`, `VersaoEdicao` e `Quebras`. |

Cada entrada de `Quebras` contém `ItemMarca`, `CodProduto` e `VersaoQuebra`.
Envie exatamente o conjunto apresentado ao operador. Se a lista estava
vazia ao abrir o diálogo, envie `Quebras: []` mesmo que outra sessão tenha
criado uma QE antes do aceite. O servidor deve recusar o conjunto desatualizado.
Com a função de falta desativada, só é possível cancelar carrinho sem QE. Nenhuma falha autoriza
substituir a operação por gravações avulsas.

## Prova da exclusão individual

Atualize primeiro o servidor. A consulta usa a estrutura existente da base.
Antes de emitir a exclusão, [ShortageDeletion](../../lib/domain/services/shortage_deletion.dart)
preserva a identidade no Hive com servidor, login, operador, linha, produto,
unidade e versão. Após o recibo ou uma resposta incerta, use apenas
`separacao.falta.exclusao.consulta`. Na reconexão ou após reiniciar, o
operador deve autenticar-se na empresa e no setor originais. A revisão
continua disponível mesmo com novos lançamentos F9 desligados.

- A lixeira identifica a `Ocorrencia` e o `ItemMarca`. Não há UUID de
  comando nem resolvedor para a exclusão. Antes da emissão, uma falha
  descarta somente a nova tentativa. Depois de emitir, o coletor só trata
  `50090` ou `50092` como recusa imediata se vierem na
  [resposta do pedido](../socket.md#canais-e-envelopes).
- Envie `Session`, `ResponseIn` e `Where` em lista de pares `key` e `value`.
  As dez chaves são `CodEmpresa`, `CodSepararEstoque`, `Item` solicitado,
  `CodUsuario` autor, `CodSetorEstoqueUsuario` (zero se nulo), `Ocorrencia`,
  `ItemMarca`, `CodCarrinho`, `CodCarrinhoPercurso` e `ItemCarrinhoPercurso`.
- Exija uma linha em `Data` com essas chaves, `Cancelada: true` e
  `Falta: "0.0000"`. Compare o UUID da ocorrência sem distinguir maiúsculas.
  [ScanReview](../../lib/data/repositories/scan_review.dart) confere a ausência
  da marca, o espelho zerado, o estágio e a cobertura dos saldos atuais.
- Atualize as grades e confirme a prova novamente antes de retirar a pendência.
  Uma consulta vazia, divergente ou indisponível mantém o bloqueio para revisão.
  Se a recuperação comprovar a remoção, o aviso é **Marca de falta removida e saldo conferido**.
  Sem recibo, informe somente a remoção comprovada. A consulta não identifica
  qual tentativa removeu a marca. Nunca repita o `delete` na recuperação.

## Recibo e reconciliação

Exija recibo único do carrinho com as cinco chaves, `CodUsuario`, `Operacao` e situação `CANCELADA`.
Mesmo com recibo, faça a [revisão entre duas consultas de versão](pendencias-carrinho.md#versão-estável-agrupamento-e-mudanças-de-qe).
Exija uma única auditoria `CP` para o percurso e estágio originais,
com motivo 1, autor, data e hora do encerramento. O carrinho físico
pode já estar em outro uso.
Para cada leitura SP anterior à confirmação, confira a mesma chave
em CA, com produto, unidade, separador e quantidade preservados. A ausência
de itens ativos por si só não comprova o cancelamento. Uma leitura ausente
ou divergente exige revisão mesmo com auditoria.
O aviso `separacao.carrinho.cancelar.listen` identifica o cancelamento do estágio.
Em todas as sessões, [CartCancellationEvents](../../lib/data/services/cart_cancellation_events.dart)
deduplica avisos de salvar e cancelar por ação, empresa e UUID.
Avisos legados de seis campos continuam identificados por sessão, resposta,
empresa, documento, percurso, estágio e carrinho. A atualização das telas usa os dados relidos.

Em `[50092]`, erro ou perda de resposta, releia o estado e mantenha o aviso
original mesmo se a consulta falhar. Se o estágio continuar aberto sem
auditoria, aguarde a [liberação para nova confirmação](pendencias-carrinho.md#quando-liberar-nova-confirmação).
Em divergência, solicite revisão.
A resolução do UUID da falta é independente dos dois cancelamentos.
Nunca reinsira uma QE como compensação.

Confira os [testes do caso de uso](../../test/domain/usecases/cancel_cart/cancel_cart_usecase_test.dart),
[confirmação](../../test/ui/widgets/cart_cancel_confirmation_dialog_test.dart),
[atualização da tela](../../test/domain/viewmodels/separation_items_viewmodel_test.dart)
e [evento remoto](../../test/data/services/cart_cancellation_events_test.dart).

Para o último carrinho, confira o [fechamento do documento](finalizacao-separacao.md).
