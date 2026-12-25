# F9 no coletor móvel

Consulte `docs/socket/falta-estoque-cliente.md` no servidor.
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

Ao consultar para registro, uma falta positiva ou a recusa `50090` específica
de ocorrência existente abre a consulta de correção. Essa troca só ocorre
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

## Gravação sem resposta

O [caso de uso](../../lib/domain/usecases/stock_shortage/stock_shortage_use_case.dart)
envia a revisão do contexto em `RevisaoEsperada`. Antes do envio, grava
o comando no Hive por URL, operador, empresa, separação e item. A soma
de verificação inclui chave local, login, comando e decisão.
O UUID de `Operacao` identifica a gravação mesmo após reconexão.

Na reconexão ou reinício, a [recuperação por UUID](recuperacao-sp-f9.md)
verifica o setor **original** mesmo sem a tela aberta. **Verificar operação**
segue o mesmo fluxo. A pendência impede a coleta da linha, o fechamento
e as exclusões protegidas do documento.

A decisão registra operação, ação e linha separadas do comando. Releia todas
as leituras do carrinho original e repita a consulta de saldo e estágio
para detectar concorrência. Os cinco filtros de `separacao.falta.cobertura`
devem identificar a linha cuja falta coincide com as marcas em quatro casas.
Sem essa consulta ou se a sessão mudar, preserve a pendência. O aviso
**F9 aplicado** ou **F9 não aplicado** identifica a separação e o item.

## Recusas do envio inicial

- Com `50090`, `50092` ou `NOT_FOUND` no envio inicial, o coletor remove
  a pendência da tentativa. Use **Recarregar contexto** antes de outra confirmação.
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
