# Integração HTTP e Socket.IO do coletor

Para investigar uma queda, comece pela [operação interrompida](#como-recuperar-uma-operação).
Para integrar um canal, confira os [envelopes](#canais-e-envelopes) e os
guias de [comunicação](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/comunicacao.md),
[proteções do cliente](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/socket/protecoes-cliente.md)
e [regras de negócio](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/expedicao/regras.md)
do servidor.
Antes de distribuir, valide os [requisitos por operação](integracao/requisitos.md)
em cada instância e base.

## Índice por operação

Para localizar um canal, use o nome completo com `rg -F` neste arquivo.
O sufixo `.listen` identifica avisos recebidos. As exceções aparecem
como **Apenas referência** (sem uso no móvel) ou **Apenas proteção**
(validação de nomes antigos). Os demais canais têm implementação local. Para o transporte consulte
[canais e envelopes](#canais-e-envelopes).

| Assunto | Canais e rotas |
| --- | --- |
| <a id="login-e-usuários"></a>[QR, login manual, vínculo e perfil](integracao/login.md) | `GET /expedicao/login-app` `POST /expedicao/login-app` `PUT /expedicao/login-app` `POST /expedicao/login-app/qr` `POST /expedicao/create-login-app` `GET /usuarios` `X-Fila` `X-Fila-Refresh` |
| [Sessão, reconexão e revogação](integracao/sessao.md) | `POST /expedicao/login-app/fila/revogar` |
| [Atribuição e retomada](proxima_separacao/regras_negocio_e_implementacao.md) | `separar.usuario.setor.consulta` `separar.usuario.setor.proxima` `separar.usuario.setor.proxima.revalidar` |
| <a id="consultas-e-atualizações-parciais"></a>[Filtros, paginação e atualização da lista](integracao/consultas.md) | `conferir.item.consulta` `separar.consulta` `separar.consulta.listen` `separar.update.listen` |
| [Avisos CRUD da lista e dos estágios](integracao/consultas.md#avisos-dos-repositórios) | `separar.insert.listen` `separar.delete.listen` `carrinho.percurso.estagio.insert.listen` `carrinho.percurso.estagio.update.listen` `carrinho.percurso.estagio.delete.listen` |
| <a id="cancelamento-da-separação-pelo-erp"></a>[Reserva de 10 s e cancelamento do documento](integracao/cancelamento-erp.md) | `separacao.cancelamento.consulta` `separacao.cancelamento.listen` |
| <a id="f12-do-documento-de-separação"></a>[F12 do documento SE e fechamento automático](integracao/finalizacao-separacao.md) | `separacao.finalizar` `separacao.finalizar.listen` `separacao.finalizar.recibo` `separar.progresso.consulta` |
| [Pendências de salvar e cancelar por UUID](integracao/pendencias-carrinho.md) | `conferencia.carrinho.agrupar.listen` `conferencia.carrinho.desagrupar.listen` `separacao.carrinho.cancelar.resolver` `separacao.carrinho.salvar.resolver` |
| <a id="f12-do-documento-de-conferência-em-outro-coletor"></a><a id="f10-e-cancelamento-de-conferência-em-outro-coletor"></a>[F12, F10 e cancelamento de conferência](integracao/conferencia.md) | `conferencia.carrinho.cancelar.listen` `conferencia.carrinho.salvar.listen` `conferencia.finalizar.listen` `conferir.consulta` |
| Apenas referência — [comando do desktop e avisos não emitidos](integracao/conferencia.md) | `conferencia.finalizar` `conferir.consulta.listen` `conferir.insert.listen` `conferir.item.insert.listen` |
| <a id="erros-e-emergência"></a>[Erros, avisos de emergência e desconexão](integracao/emergencia.md) | `servidor.emergencia.listen` |
| <a id="abertura-transacional"></a>[Início e abertura de carrinho](integracao/abertura.md) | `separacao.carrinho.abrir` `separacao.carrinho.contexto` `separacao.iniciar` |
| [F6 remoto, versão de edição e último uso](integracao/reabertura.md) | `separacao.carrinho.abrir.listen` `separacao.carrinho.edicao` `separacao.carrinho.reabrir.listen` |
| <a id="f7-e-f8-por-setor-em-outro-coletor"></a>[F7 e F8 remotos por setor](integracao/lotes-setor.md) | `separacao.carrinho.reconferirTudo.listen` `separacao.carrinho.separarTudo.listen` |
| <a id="recuperação-de-sp-e-f9"></a>[Recuperação SP e F9 por UUID](integracao/recuperacao-sp-f9.md) | `separacao.falta.cobertura` `separacao.falta.correcao.resolver` `separacao.falta.registro.resolver` `separacao.item.bipar.resolver` |
| [Impressão de ticket](integracao/impressao.md) | `separar.estoque.item.impresso.consulta` |
| <a id="exclusão-física-e-saldo"></a>Lixeira de [SP](integracao/bipagem.md#exclusão-física-e-saldo) ou [QE](integracao/cancelamento-carrinho.md) | `separacao.item.delete` `separacao.falta.exclusao.consulta` |
| <a id="bipagem-individual"></a>[Bipagem SP](integracao/bipagem.md) | `separacao.item.bipar` `separacao.item.insert.listen` `separar.item.consulta.update.listen` `separar.item.select` |
| <a id="recuperação-pelo-f11-do-desktop"></a>[F11 remoto e sobras pendentes](integracao/recuperacao-f11.md) | `separacao.carrinho.recuperar.bloqueios` `separacao.carrinho.recuperar.itens.listen` `separacao.carrinho.recuperar.listen` |
| <a id="salvamento-transacional"></a>[Salvar o carrinho SE](integracao/salvamento.md) | `separacao.carrinho.salvar` `separacao.carrinho.salvar.listen` |
| <a id="pré-requisitos-por-operação"></a>[Compatibilidade e migrações por operação](integracao/requisitos.md) | Versões e recursos |
| <a id="falta-de-estoque-no-exp"></a><a id="registro-e-correção"></a><a id="gravação-sem-resposta"></a>[F9, registro, correção e avisos de QE](integracao/falta-estoque.md) | `separacao.falta.contexto` `separacao.falta.correcao` `separacao.falta.correcao.contexto` `separacao.falta.correcao.listen` `separacao.falta.registro` `separacao.falta.registro.listen` `separacao.item.delete.listen` |
| <a id="cancelamento-de-qe-e-do-carrinho"></a><a id="cancelamento-no-servidor-1140"></a>[Excluir QE ou cancelar carrinho SE](integracao/cancelamento-carrinho.md) | `separacao.carrinho.cancelar` `separacao.carrinho.cancelar.listen` |

## Consultas e caminhos de repositório

Consulte os [filtros e limites](integracao/consultas.md).
Estes nomes também aparecem em verificações que impedem o envio de CRUD.

| Objeto | Identificadores |
| --- | --- |
| Separação | `separar.select` `separar.insert` `separar.update` `separar.delete` |
| Demanda e unidade | `separar.item.consulta` `separar.item.unidade.medida.consulta` |
| Leituras | `separacao.item.consulta` `separacao.item.resumo.consulta` `separacao.item.select` |
| Apenas proteção — [filtro de conferência](integracao/consultas.md) | `conferencia.item.consulta` |
| Apenas proteção — caminhos antigos de bipagem | `separacao.item.insert` `separacao.item.update` |
| Conferência | `conferir.select` `conferir.insert` `conferir.update` `conferir.delete` |
| Itens de conferência | `conferir.item.select` `conferir.item.insert` `conferir.item.update` `conferir.item.delete` |
| Carrinho | `carrinho.consulta` `carrinho.conferir.consulta` `carrinho.select` `carrinho.insert` `carrinho.update` `carrinho.delete` |
| Percurso | `carrinho.percurso.select` `carrinho.percurso.insert` `carrinho.percurso.update` `carrinho.percurso.delete` |
| Estágio | `carrinho.percurso.estagio.consulta` `carrinho.percurso.estagio.select` `carrinho.percurso.estagio.insert` `carrinho.percurso.estagio.update` `carrinho.percurso.estagio.delete` |
| Estágio de expedição | `expedicao.percurso.estagio.select` `expedicao.percurso.estagio.insert` `expedicao.percurso.estagio.update` `expedicao.percurso.estagio.delete` |
| Agrupamento | `carrinho.percurso.agrupamento.consulta` `carrinho.percurso.agrupamento.select` `carrinho.percurso.agrupamento.insert` `carrinho.percurso.agrupamento.update` `carrinho.percurso.agrupamento.delete` |
| Auditoria | `expedicao.cancelamento.select` `expedicao.cancelamento.insert` `expedicao.cancelamento.update` `expedicao.cancelamento.delete` |
| Produto e setor | `estoque.produto.consulta` `setor.estoque.select` `setor.estoque.insert` `setor.estoque.update` `setor.estoque.delete` |

## Canais e envelopes

HTTP e Socket.IO compartilham o host e a porta do Node. Login e usuários
usam HTTP. Carrinho, separação e conferência usam Socket.IO. As rotas HTTP
`/expedicao/separacao` e `/expedicao/conferir` sem `/notify` retornam 501.
Uma resposta de `GET /health` confirma acesso HTTP. A consulta ao banco
ainda pode falhar.

| Etapa | Comportamento |
| --- | --- |
| HTTP | `DioConfig` usa 10 s para conectar e 30 s para enviar ou receber. |
| Conexão Socket.IO | `SocketConfig` usa WebSocket sem token no handshake. `waitForSocketConnect` limita a espera a 15 s. |
| Prontidão | `SocketReadyGate` aguarda até 8 s por conexão com identificador de sessão. |
| Pedido | JSON serializado no evento `${socket.id} <evento>`. `Session` identifica a conexão. `ResponseIn` é o UUID do canal de resposta desse pedido. |
| Resposta | O [helper](../lib/core/network/socket_request_helper.dart) aceita texto JSON ou mapa, espera por padrão 30 s e remove o listener mesmo em falha. |
| Notificação | O coletor escuta o nome literal `*.listen`, sem prefixo de sessão. O servidor emite os eventos. |

O helper envia um objeto em `Mutation` por padrão. Para comandos que exigem
uma lista com uma linha, use `singleElementList: true`. Confira o formato no
guia da operação. Nas respostas de sucesso, o helper exige uma lista em
`Data` para consultas ou `Mutation` para gravações. Lista vazia é válida
no transporte. Campo ausente ou nulo causa erro. Cada operação ainda
valida seu recibo. Os avisos seguem os próprios contratos.

Antes de interpretar `Data`, `Mutation` ou `Error`, o coletor exige que
`Session` e `ResponseIn` estejam presentes no corpo e sejam idênticos aos
do pedido, inclusive em consultas paginadas e resoluções. Uma resposta
divergente no canal correto é descartada sem renovar o prazo. A sessão
precisa continuar ativa até o fim da leitura. Se o prazo vencer após o envio,
preserve a pendência para resolução, mesmo que uma resposta descartada
tenha indicado `[50092]`. Essa conferência não se aplica a avisos `*.listen`.

## Como recuperar uma operação

Reconecte ao mesmo servidor com a empresa, o login e o operador originais.
Após reiniciar o aplicativo, [entre novamente](integracao/sessao.md#reconexão-e-restauração).
Preserve os dados locais. Uma queda antes de receber o resultado de uma
gravação pode deixar a tentativa pendente.
**Não repita a gravação para descobrir se ela foi aplicada.**

| Operação interrompida | Próxima verificação |
| --- | --- |
| [Próxima Separação](proxima_separacao/regras_negocio_e_implementacao.md#escolha-do-documento) | Após perder a resposta da atribuição, toque novamente para retomar a fila. |
| [Início ou abertura de carrinho](integracao/abertura.md) | Recarregue documento, percurso e estágio. Confira o que já está aberto antes de uma nova ação. |
| [Bipagem ou lançamento de falta pelo F9](integracao/recuperacao-sp-f9.md#sequência-de-recuperação) | Aguarde a decisão da tentativa e a releitura dos saldos. Para o F9, mantenha o setor original. |
| [Exclusão de leitura física (SP)](integracao/bipagem.md#exclusão-física-e-saldo) | Confira a leitura e o saldo atuais. |
| [Exclusão de marca de falta (QE)](integracao/cancelamento-carrinho.md#prova-da-exclusão-individual) | No setor original, aguarde a confirmação da ocorrência cancelada, da marca removida e da falta zerada. |
| [Salvar ou cancelar o carrinho](integracao/pendencias-carrinho.md#resolução-do-uuid-e-autoria) | Confira a decisão da tentativa e o estado do carrinho, inclusive se outra sessão o encerrou. |
| [Fechamento do documento](integracao/finalizacao-separacao.md#fechamento-após-salvar-ou-cancelar-o-último-carrinho) | Confira o recibo do documento e o percurso. O recibo do carrinho confirma apenas o estágio. |
| [Cancelamento definitivo pelo ERP](integracao/cancelamento-erp.md#cancelamento-definitivo-e-pendências) | Mantenha a edição bloqueada. A revisão depende da auditoria do documento e do estágio original. |

Em cada consulta, use a `Session` atual e um novo `ResponseIn`. Quando
houver `Operacao`, preserve o UUID da ação original. Consultar um recibo
é uma leitura. Chamar `.resolver` pode impedir definitivamente a execução
tardia daquele UUID. Use o resolvedor somente para uma tentativa pendente
sem decisão confirmada. Com a decisão já gravada, retome as verificações.
