# Erros e emergência

`BaseApiService` preserva status, código, mensagem e detalhes de validação
HTTP sem expor o corpo bruto. Em Socket.IO, o envelope de erro traz
`Error` e pode incluir `Code` e `RequestId`. `SocketErrorInfo` e `DataError`
preservam os dados de diagnóstico e o prefixo da mensagem.

| Prefixo | Tratamento |
| --- | --- |
| `[SQL-CONN]` | Informar indisponibilidade do banco sem repetir em ciclo. |
| `[SQL-1222]` | Tratar como bloqueio de registro e orientar nova tentativa após liberação. |
| `[INVALID_PAYLOAD]` | `ValidationFailure` |
| Códigos de negócio como `[50014]` | `BusinessFailure` |

Em falha de leitura, encerre o carregamento, registre a causa e a pilha e
mostre uma ação de recuperação. Preserve a diferença entre falha de
transporte, erro de interpretação e consulta válida sem registros.

Antes de tratar um erro como recusa, confira a
[identificação da resposta](../socket.md#canais-e-envelopes). Se a resposta
se perdeu, siga a [recuperação da operação](../socket.md#como-recuperar-uma-operação).
A operação transacional do carrinho tem evento específico. Não acrescente
`transacao: true` ao CRUD.

## Aviso e encerramento da sessão

`ServidorEmergenciaService` escuta `servidor.emergencia.listen` com
`allEvent: true`. O evento traz `Data` sem `Session`. A tela exibe
`Mensagem` diretamente. Com `Acao=nenhuma`, a conexão permanece ativa.
Com `Acao=desconectar`, o coletor bloqueia consultas, gravações e reconexão
automática. O picking cancela a espera e a fila de ressincronização,
sem reenviar operações em andamento. O usuário pode reconectar pelo diálogo
de sessão encerrada. O coletor não chama o endpoint interno de emergência.
