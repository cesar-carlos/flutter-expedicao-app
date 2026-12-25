# Integração HTTP e Socket.IO do coletor

O contrato de referência fica em `D:\Developer\Node\expedicao-server\docs`.
Consulte `comunicacao.md`, `socket/protecoes-cliente.md` e `expedicao/regras.md`
para as regras gerais. Confira separadamente a versão implantada e as
migrações de cada base antes de distribuir o coletor.

## Índice por operação

Escolha o guia da operação. Consulte [canais e envelopes](#canais-e-envelopes) ao alterar o transporte.

| Assunto | Canal ou rota de referência |
| --- | --- |
| <a id="login-e-usuários"></a>[QR, login manual, vínculo e perfil](integracao/login.md) | `/usuarios` |
| [Sessão, reconexão e revogação](integracao/sessao.md) | `X-Fila-Refresh` |
| [Atribuição e retomada](proxima_separacao/regras_negocio_e_implementacao.md) | `separar.usuario.setor.proxima` |
| <a id="consultas-e-atualizações-parciais"></a>[Filtros, paginação e atualização da lista](integracao/consultas.md) | `separar.consulta.listen` |
| <a id="cancelamento-da-separação-pelo-erp"></a>[Reserva de 10 s e cancelamento do documento](integracao/cancelamento-erp.md) | `separacao.cancelamento.consulta` |
| <a id="f12-do-documento-de-separação"></a>[F12 do documento SE e fechamento automático](integracao/finalizacao-separacao.md) | `separacao.finalizar` |
| [Pendências de salvar e cancelar por UUID](integracao/pendencias-carrinho.md) | `separacao.carrinho.salvar.resolver` |
| <a id="f12-do-documento-de-conferência-em-outro-coletor"></a><a id="f10-e-cancelamento-de-conferência-em-outro-coletor"></a>[F12, F10 e cancelamento de conferência](integracao/conferencia.md) | `conferencia.finalizar.listen` |
| <a id="erros-e-emergência"></a>[Erros, avisos de emergência e desconexão](integracao/emergencia.md) | `servidor.emergencia.listen` |
| <a id="abertura-transacional"></a>[Início e abertura de carrinho](integracao/abertura.md) | `separacao.carrinho.abrir` |
| [F6 remoto, versão de edição e último uso](integracao/reabertura.md) | `separacao.carrinho.reabrir.listen` |
| <a id="f7-e-f8-por-setor-em-outro-coletor"></a>[F7 e F8 remotos por setor](integracao/lotes-setor.md) | `separarTudo.listen / reconferirTudo.listen` |
| <a id="bipagem-individual"></a><a id="recuperação-de-sp-e-f9"></a><a id="exclusão-física-e-saldo"></a>[Bipagem SP, resolução e exclusão física](integracao/bipagem.md) | `separacao.item.bipar` |
| <a id="recuperação-pelo-f11-do-desktop"></a>[F11 remoto e sobras pendentes](integracao/recuperacao-f11.md) | `separacao.carrinho.recuperar.bloqueios` |
| <a id="salvamento-transacional"></a>[Salvar o carrinho SE](integracao/salvamento.md) | `separacao.carrinho.salvar` |
| <a id="pré-requisitos-por-operação"></a>[Compatibilidade e migrações por operação](integracao/requisitos.md) | Versões e recursos |
| <a id="falta-de-estoque-no-exp"></a><a id="registro-e-correção"></a><a id="gravação-sem-resposta"></a>[F9, registro, correção e recuperação de QE](integracao/falta-estoque.md) | `separacao.falta.registro` |
| <a id="cancelamento-de-qe-e-do-carrinho"></a><a id="cancelamento-no-servidor-1140"></a>[Excluir QE ou cancelar carrinho SE](integracao/cancelamento-carrinho.md) | `separacao.carrinho.cancelar` |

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

`ResponseIn` identifica o pedido de transporte. Quando houver `Operacao`,
esse UUID identifica a ação de negócio mesmo após uma troca de conexão.
Em caso de perda da resposta, use o procedimento de recuperação da ação.
Não reenvie gravações automaticamente.
