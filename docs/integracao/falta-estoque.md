# F9 no coletor móvel

Consulte `expedicao-server/docs/socket/falta-estoque-cliente.md` no servidor.
Para homologação, escolha um [cenário manual](../separacao/falta-estoque-teste-manual.md#escolha-do-cenário).
O roteiro distingue os casos previstos das [evidências no emulador](../separacao/falta-estoque-teste-manual.md#validação-executada--reabertura-da-observação-2026-12-07).

Confira os [requisitos para habilitar o F9](requisitos.md).

## Registro e correção

Use o menu de opções para o próximo item ou a lista para selecionar a linha.
Empresa, separação e item solicitado identificam a linha. A marca de falta
(QE) tem chave própria.

| Ação | Consulta e comando | Valores iniciais |
| --- | --- | --- |
| Informar falta | `separacao.falta.contexto` → `separacao.falta.registro` | Saldo disponível, com seleção de carrinho, percurso e estágio. |
| Alterar falta | `separacao.falta.correcao.contexto` → `separacao.falta.correcao` | Total da falta atual e último `Motivo`. Preserva ocorrência, marca e destino. |

As duas consultas usam `CodEmpresa`, `CodSepararEstoque`, `Item` solicitado,
`CodUsuario` e `CodSetorEstoqueUsuario`. Ao consultar o registro, o coletor
abre a correção se encontrar falta positiva ou receber a recusa `50090`
específica de ocorrência existente. Essa troca só ocorre
na consulta. Uma recusa ao gravar exige nova decisão do operador.
O motivo é obrigatório e aceita até 1.000 caracteres. Sem `Motivo` na
resposta de servidores antigos, a observação abre vazia. Notificações
não sobrescrevem a edição em andamento.

O total positivo substitui a falta anterior e pode chegar até o solicitado
menos o físico. Para zerar, use **Produtos Separados → Cancelar falta**.
A tela aceita vírgula ou ponto e até quatro casas decimais. O protocolo
usa ponto e quatro casas decimais.
Confira o [cálculo do saldo e avanço](../separacao/picking-implementation-analysis.md#saldo-e-avanço)
e o [fechamento do carrinho](../separacao/auto-save-implementation.md).
A decisão final sobre fechamento e conferência cabe ao servidor.

## Comando e recibo

O [caso de uso](../../lib/domain/usecases/stock_shortage/stock_shortage_use_case.dart)
envia uma linha em `Mutation` com as cinco chaves da consulta, o destino
(`CodCarrinho`, `CodCarrinhoPercurso` e `ItemCarrinhoPercurso`), `SessionId`,
`Operacao`, `Total`, `Motivo` e `RevisaoEsperada`. Copie a `Revisao` do
contexto sem alterá-la. Na correção, use o destino original e inclua
`Ocorrencia` e `ItemMarca`. A ocorrência identifica a falta durante
todo o ciclo. Cada nova confirmação tem seu próprio UUID em `Operacao`.

O [repositório](../../lib/data/repositories/stock_shortage_repository.dart)
confere empresa, separação, item, operação e UUID da ocorrência no recibo.
`Falta` deve coincidir com o `Total` enviado. Na correção, a ocorrência
precisa ser a mesma do contexto.

## Gravação sem resposta

Antes do envio, o coletor grava o comando no Hive por URL, operador,
empresa, separação e item. O login fica no registro local, fora do comando.
A soma de verificação inclui chave local, login, comando e decisão.

Na reconexão ou reinício, mesmo sem a tela aberta, e em **Verificar operação**,
siga a [recuperação por UUID](recuperacao-sp-f9.md#sequência-de-recuperação)
com [cobertura QE](recuperacao-sp-f9.md#cobertura-qe). A pendência impede a
coleta da linha, o fechamento e as exclusões protegidas do documento.
A resposta do resolvedor traz uma linha em `Mutation` com apenas
`CodEmpresa`, `CodSepararEstoque`, `Item`, `Operacao` e `Aplicada` booleana.
O aviso **F9 aplicado** ou **F9 não aplicado** identifica a separação e o item.

## Recusas do envio inicial

- Com `50090`, `50092` ou `NOT_FOUND` em uma
  [resposta do pedido original](../socket.md#canais-e-envelopes), o coletor
  remove a pendência da tentativa. Use **Recarregar contexto** antes de
  outra confirmação.
- `50091` pode indicar conflito de UUID. Preserve o comando, consulte o
  resolvedor e encaminhe para revisão se o conflito persistir.
- Uma falha do resolvedor não equivale a uma recusa inicial.

## Avisos de outras sessões

`separacao.falta.registro.listen` e `separacao.falta.correcao.listen`
trazem `Session`, `ResponseIn` e uma linha em `Mutation` com `CodEmpresa`,
`CodSepararEstoque`, `Item` e `Operacao`. Trate também
`separacao.item.delete.listen` em situação QE. Esses avisos invalidam
saldos na mesma empresa e separação mesmo sem pendência local. Releia
documento, carrinho e grade. Invalide o formulário aberto sem sobrescrever
a edição e recarregue o contexto antes de confirmar. Descarte respostas
da sessão anterior.

Para excluir a marca, consulte [cancelamento de QE](cancelamento-carrinho.md).
