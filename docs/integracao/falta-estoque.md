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
o comando no Hive por URL, operador, empresa, separação e item.
O UUID de `Operacao` identifica a gravação mesmo após reconexão.

- Após o recibo de sucesso ou a resolução do UUID, o coletor mantém o
  bloqueio até reler o documento, a linha com saldos exatos, o estágio e
  todas as leituras do carrinho original. Confere novamente o saldo e o
  estágio para detectar alterações concorrentes. Se a consulta falhar ou
  a sessão mudar, preserva o comando no dispositivo para nova verificação.
  Antes da primeira releitura, o Hive guarda a decisão com operação,
  ação e linha separadas da mutação original. A soma de verificação inclui
  a chave local, login, comando e decisão. Divergências mantêm a pendência
  bloqueada. Registros antigos sem versão e sem soma de verificação exigem
  nova resolução por UUID, mesmo com decisão local. Após queda com decisão salva,
  repetir somente as consultas. A consulta `separacao.falta.cobertura` usa
  os cinco filtros de contexto e confere a marca vinculada à linha em
  todos os carrinhos. A falta atual precisa coincidir com o saldo da linha
  em quatro casas. Sem essa consulta no servidor a revisão fica pendente.
  Atualize o servidor antes do coletor.
  A recuperação automática mostra **F9 aplicado** ou **F9 não aplicado**
  com a separação e o item. O resultado identifica a tentativa original.
  O saldo atual pode refletir uma alteração posterior.
- O coletor remove a pendência se o envio inicial do F9 receber recusa com código `50090`,
  `50092` ou `NOT_FOUND`. Após recusa, use **Recarregar contexto**.
  O código `50091` pode indicar conflito de UUID. Preservar o comando
  e verificar pelo resolvedor. Se o conflito persistir, revisar a operação.
- Avisos de recuperação SP e F9 ficam no Hive até **Entendi**. Somente o
  login original na mesma base, empresa e usuário recebe o aviso novamente.
  Avisos inválidos são preservados para diagnóstico e não interrompem a fila.
  Trocar de setor invalida verificações em andamento e reavalia as pendências
  compatíveis com o novo setor, mesmo sem trocar de login ou de socket.
  Em caso de revisão desatualizada (`50092`), confira os valores atuais
  antes de confirmar uma nova operação.
- Resposta inconclusiva mantém conteúdo, UUID e `SessionId`. Na reconexão
  ou reinício, o coletor verifica as pendências do servidor, empresa, login,
  operador e setor originais mesmo sem a tela aberta. A recuperação automática
  e **Verificar operação**, quando ainda não há decisão, usam `separacao.falta.registro.resolver` ou
  `separacao.falta.correcao.resolver` com a foto original, sem repetir a
  gravação. Uma decisão negativa sela o UUID e exige novo contexto. Se a
  resposta divergir ou faltar, a pendência permanece.
- Avisos de registro, correção e exclusão de QE invalidam os saldos das
  telas da mesma empresa e separação mesmo sem pendência local. A lista
  relê o documento. O carrinho e a grade recarregam os itens atuais.
  Uma alteração remota de saldo invalida o formulário aberto do F9.
  Recarregue o contexto antes de confirmar. Uma resposta recebida após
  trocar de operador não confirma a operação na nova sessão.
- A pendência bloqueia coleta da linha, fechamento e exclusões protegidas
  do documento. Trocar operador ou URL mantém as pendências isoladas.
  Resolva-as antes de trocar a base por trás da mesma URL.

Para excluir a marca, consulte [cancelamento de QE](cancelamento-carrinho.md).
