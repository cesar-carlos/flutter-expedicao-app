# Falta de estoque — roteiro de teste manual

Use a [matriz de decisões e testes de regressão](bipagem-f9.md) para escolher o cenário.
Os cenários abaixo descrevem resultados esperados.
A única [validação registrada neste roteiro](#validação-executada--reabertura-da-observação-2026-12-07)
foi a reabertura da observação no emulador. A integração está em
[Integração com o servidor](../integracao/falta-estoque.md).
O contrato de negócio permanece nos documentos do servidor
`expedicao-server/docs/socket/bipagem.md`, `expedicao-server/docs/socket/falta-estoque-cliente.md`,
`expedicao-server/docs/socket/falta-estoque-correcao-implementacao.md`,
`expedicao-server/docs/socket/cancelamento-carrinho.md` e `expedicao-server/docs/socket/salvamento-carrinho.md`.

## Escolha do cenário

Consulte a [preparação](#preparação) e o cenário do ajuste. Registre o resultado em [evidências](#evidências-e-aprovação).

- [Registro e persistência](#1-registro-e-persistência)
- [Correção do total](#2-correção-do-total)
- [Validação de entrada](#3-validação-de-entrada)
- [Cancelamento individual e do carrinho](#4-cancelamento-individual-e-do-carrinho)
- [Exclusão de QE sem resposta](#exclusão-de-qe-sem-resposta)
- [Autoria, setor e estado do documento](#5-autoria-setor-e-estado-do-documento)
- [Fechamento e conferência](#6-fechamento-e-conferência)
- [Resposta perdida, reinício e concorrência](#7-resposta-perdida-reinício-e-concorrência)
- [Respostas trocadas, bloqueios e cancelamento pelo ERP](#respostas-trocadas-bloqueios-e-cancelamento-pelo-erp)
- [Foco, teclado e scanner](#8-foco-teclado-e-scanner)

## Preparação

- Usar uma base/cópia autorizada para testes, sem pedidos reais.
- Registrar as versões do coletor e do servidor, a base, a origem do documento
  e as migrações verificadas. Conferir os [pré-requisitos por operação](../integracao/requisitos.md)
  antes do ensaio, inclusive para carrinhos sem faltas.
- Testar o lançamento com o F9 habilitado e conferir que o APK padrão oculta a ação.
- Preparar usuário A com setor permitido e usuário B para testar autoria.
- Abrir documento SEPARANDO, percurso EM SEPARACAO e estágio SEPARANDO.
- Preparar uma linha de 10 unidades solicitadas e coletar 7 físicas.
  Manter o carrinho aberto até concluir registro, correção e cancelamento.
- Reservar documentos independentes para fechamento parcial, falta total e
  recusas por estágio, conferência ou armazenagem.

**Como conferir os saldos.** A marca `QE` representa a quantidade em falta.
O saldo para coleta é o solicitado menos o físico e a falta ativa. Com 10
solicitadas, 7 físicas e falta 3, o saldo é zero. Para voltar a coletar uma
unidade, alterar o total da falta para 2. Para liberar as três, cancelar a
marca em **Produtos Separados**.

## 1. Registro e persistência

1. Aguardar a conclusão das leituras pendentes. Abrir **Informar falta** em
   **Produtos Pendentes** na linha escolhida ou no menu de opções para o
   próximo item do picking.
2. Conferir separação, item, produto, unidade, carrinho e saldos.
3. Conferir que **Total não encontrado** vem preenchido com `3,0000`, sem
   gravação automática; informar motivo `Teste manual — falta parcial`.
4. Tocar em **Registrar falta**, aguardar confirmação e **Voltar ao picking**.
5. Atualizar e sair/entrar novamente na separação.

Esperado: solicitado 10, físico 7 e falta 3, com marca QE persistida. O item
está totalmente tratado, mas o físico continua 7. A nova abertura deve permitir
alteração da falta existente, sem duplicá-la. Duplo toque não deve criar duas
ocorrências. Confirmar o estado também na consulta do servidor/desktop.

### Registro antes de terminar a coleta

Usar outra linha com demanda 10 e um próximo item disponível:

1. Coletar 5 físicas, abrir **Informar falta** e conferir o preenchimento `5,0000`.
2. Trocar o total para `3,0000`, preencher o motivo e confirmar.
3. Ao voltar, conferir **Separado / previsto: 5/7,0000** e restante `2,0000`.
   O campo central continua sendo a quantidade por leitura, normalmente `1`.
4. Tentar digitar quantidade 3: o seletor deve limitar a 2. Leitura convertida
   por embalagem que exceda o saldo deve ser recusada antes de gravar.
5. Coletar mais uma unidade: físico 6 e restante `1,0000`.
6. Coletar a sétima: deve avançar ao próximo item, sem tentar coletar até 10.
7. Atualizar: físico 7 e falta 3 permanecem separados, sem criação de físico QE.

Também conferir que corrigir ou cancelar a falta atualiza os indicadores sem
precisar mudar de item. Em teste controlado de recusa da última coleta, o
coletor deve mostrar o erro, restaurar físico 6 e voltar ao item com saldo 1.
Sem falta, demanda 10 e físico 5 continuam mostrando previsto 10 e saldo 5.

## 2. Correção do total

| Ação, com motivo preenchido | Resultado esperado |
| --- | --- |
| Abrir **Alterar falta**, trocar 3 por 2 e **Salvar alteração** | Físico 7, falta 2, saldo restante 1 |
| Atualizar e reabrir | Falta continua 2 |
| Trocar 2 por 3 | Falta final 3, não 5 |
| Tentar total 4 | Recusa por ultrapassar solicitado; valor anterior preservado |
| Informar zero | Validação; nenhuma exclusão automática |

Verificar nas evidências que ocorrência, marca e carrinho/estágio originais
permanecem. Se houver outro carrinho aberto, a correção não pode transferir a
falta para ele. Uma recusa de negócio que não seja ocorrência existente não
deve provocar tentativa automática de correção.

Ao reabrir **Alterar falta**, conferir também que **Motivo / observação**
contém o texto salvo, incluindo acentos e quebras de linha. Alterar o texto,
salvar, voltar ao picking e reabrir: deve aparecer a observação mais recente.
Conferir outra linha para garantir que não reutiliza a observação anterior.
Esse teste exige o servidor atualizado com `Motivo` no contexto de correção;
sem esse campo, a versão anterior continua abrindo com observação vazia.

## 3. Validação de entrada

Executar em registro e correção, conferindo que entradas inválidas não gravam:

| Entrada | Resultado esperado |
| --- | --- |
| Quantidade vazia, zero, negativa ou texto | Validação clara |
| `1,12345` | Recusa, sem arredondamento silencioso |
| Motivo vazio ou apenas espaços | Recusa |
| Motivo acima de 1.000 caracteres | Limite de entrada ou validação explícita |
| Físico + falta maior que solicitado | Recusa, preservando saldos anteriores |
| `2,5000` em linha que admita fração e tenha saldo | Quantidade exata 2,5 após reler |

## 4. Cancelamento individual e do carrinho

### Uma falta em Produtos Separados

Usar uma linha com 10 solicitadas, 7 físicas e falta 3 no estágio aberto.

1. Abrir **Produtos Separados** e tocar em **Cancelar falta** na marca QE.
   Conferir o produto e o total `3,0000`. Desistir e verificar que não houve gravação.
2. Reabrir a confirmação e aceitar. Conferir um único `separacao.item.delete`
   com a marca e a versão consultadas. Atualizar a tela.
3. Verificar que a marca saiu da lista ativa. O físico permanece 7, a falta
   passa a zero e o saldo disponível para coleta volta a 3.
4. Registrar falta 3 novamente com contexto atualizado. Deve existir uma
   única ocorrência ativa para a linha.

### Exclusão de QE sem resposta

1. Interrompa a resposta da exclusão após o envio. Reinicie o aplicativo
   sem limpar os dados. Entre com o mesmo login, empresa, operador e setor.
2. Confira a [consulta da ocorrência e da marca originais](../integracao/cancelamento-carrinho.md#prova-da-exclusão-individual).
   Simule uma resposta vazia, outra marca ou uma falha de recarga. A
   exclusão deve continuar pendente mesmo que a marca já tenha sumido
   da tela. Não deve sair outro `delete` nem uma resolução por UUID do F9.
3. Restabeleça a consulta. Confira a prova antes e depois da revisão dos
   saldos e das grades. Com a falta zerada e o físico preservado, o aviso
   deve confirmar a remoção sem atribuí-la à sessão que perdeu a resposta.

### Conflito na lixeira

1. Com os mesmos saldos iniciais, abrir a confirmação de cancelamento da falta 3.
2. Em outra sessão do mesmo autor, corrigir a falta para 2 e salvar.
3. Confirmar na primeira sessão. Conferir a recusa `[50092]` e a releitura
   com físico 7, falta 2 e saldo 1. A marca deve continuar ativa.
4. Verificar que o alerta permanece se a releitura falhar. Após atualizar,
   uma nova exclusão exige outra confirmação, agora do total `2,0000`.

### Cancelamento integral em duas sessões

Em cópia isolada, repetir cada caso com um estágio SE aberto e observar
uma segunda sessão. A homologação do servidor não substitui este ensaio.

1. Usar duas QEs próprias, uma após a primeira página, e físicos. Conferir
   produtos, marcas e totais antes de confirmar. Desistir e verificar zero
   gravações. Confirmar e verificar um único `separacao.carrinho.cancelar`,
   duas versões originais, físicos CA, faltas zeradas, estágio CANCELADA,
   uma auditoria CP e liberação do carrinho. Conferir itens, progresso e
   documento atualizados nas duas sessões sem duplicar o evento.
2. Em outra sessão do mesmo autor, alterar a segunda QE enquanto o diálogo
   estiver aberto. Confirmar na primeira e esperar `[50092]` sem
   cancelamento parcial. Repetir abrindo com lista vazia e registrando
   uma falta depois. O pedido ainda deve enviar `Quebras: []`. Conferir
   a recusa, o estágio aberto e a nova QE preservada, sem reenvio automático.
3. Com falta desativada e sem QE, confirmar a lista vazia normalmente.
   Com QE, recusar. Recusar também QE de outro autor mesmo para supervisor,
   estágio fechado por F12, versão inválida e destino divergente.
4. Simular perda da resposta após commit. Conferir que o coletor usa
   `separacao.carrinho.cancelar.resolver` com o UUID original e relê estágio,
   autor, físicos, QEs e auditoria CP mesmo se o carrinho já estiver em
   novo uso. Não repetir a gravação. Testar também `Aplicada=false` com
   estágio aberto e sem auditoria. Exigir revisão antes de nova confirmação.
   Em divergência, manter a pendência. Forçar falha de releitura e
   conferir que o aviso original permanece tanto na lixeira quanto no
   carrinho. Nenhum erro deve iniciar a sequência antiga de gravações.
5. Com uma leitura FN em estágio aberto, tentar preparar o cancelamento.
   Esperar recusa `50092` antes do envio e conferir que nada foi gravado.
   Em outro cenário, usar um estágio válido com leituras SP. Após cancelar,
   conferir cada SP pela chave original em CA. Em teste com resposta simulada, omitir um físico ou
   alterar a quantidade de um CA. Mesmo com a auditoria CP correta, esperar
   aviso de divergência e nenhum novo envio.

## 5. Autoria, setor e estado do documento

Usar casos independentes e conferir que recusas preservam os dados.

| Cenário | Resultado esperado |
| --- | --- |
| B tenta corrigir ou cancelar falta criada por A | Recusa de autoria |
| Setor do usuário e da linha positivos e diferentes | Registro recusado por setor |
| Setores positivos iguais | Setor permite; demais validações permanecem |
| Um dos setores zero/nulo | Não recusa apenas por diferença de setor |
| Estágio original fechado | Correção/cancelamento recusados; registro em estágio fechado também recusado |
| Conferência ou armazenagem ativa | Registro e correção recusados. Conferir que a marca existente foi preservada na tentativa de correção |
| Ocorrência com retirada da venda | Correção recusada |
| Compra (`CP`) sem V000018 válida ou com tentativa de migração pendente | Recusa `50090`. Solicitar revisão do histórico da base, sem trocar a origem nem reenviar automaticamente |
| Falta desativada no coletor | Registro e correção indisponíveis. Cancelamento integral permitido apenas sem QE, pelo evento transacional |

Reabertura do estágio não dispensa autoria, conferência ou outras condições.
Se uma condição não puder ser montada pela UI, registrar o caso como não
executado e solicitar uma massa de teste válida ao responsável pelo servidor.

## 6. Fechamento e conferência

Usar um documento de uma linha por caso. Tratar toda a demanda e salvar
todos os carrinhos da tentativa. Conferir o estágio de cada carrinho
(`SEPARADO`) separadamente da situação do documento e do percurso.
Repetir para orçamento de balcão (`OB`) e compra (`CP`) com armazenagem habilitada.

| Documento independente | Resultado esperado após salvar e reler |
| --- | --- |
| Solicitado 10, físico 7, falta 3 | `SEPARADO PARCIAL`. Somente as 7 físicas seguem para conferência (OB) ou armazenagem (CP) |
| Solicitado 10, físico 0, falta 10 | Salvar o carrinho só com QE. Esperar `PENDENCIA ESTOQUE`, sem gerar conferência nem armazenagem |
| Solicitado 10, físico 10, sem falta | `SEPARADO`. As 10 físicas seguem para a etapa correspondente |

A situação exibida deve corresponder à persistida pelo servidor. QE não pode
virar FN, quantidade física ou item de conferência. Sucesso de registro não
comprova devolução comercial nem entrega de aviso ao lançador.

### Salvamento com duas sessões

1. Use o servidor com [salvamento transacional](../integracao/salvamento.md).
   Abra o mesmo carrinho em duas sessões autorizadas. Salve na primeira e
   confirme a atualização do estágio e do documento na segunda.
2. No picking e na lista de carrinhos, use mais de uma página com físicos
   e QE. Confira as contagens no diálogo. Altere uma quantidade na segunda
   sessão com o diálogo aberto. Confirme na primeira e verifique que o pedido
   manteve os valores originais. Espere `50092` e releitura sem gravações
   parciais. Repita concorrendo com cancelamento.
3. Interrompa a resposta após o commit. Confira a decisão do UUID, o
   histórico, o autor, as FN e as QE, sem segundo envio. Repita com uso
   posterior em percurso de número menor. A recuperação deve aceitar o
   reuso se a [cronologia](../integracao/pendencias-carrinho.md#cronologia-do-carrinho)
   e o cadastro atual forem coerentes. Simule sobreposição ou fim ausente
   no uso anterior e confira que a pendência permanece.
4. Confira um fechamento só com QE e outro com físicos e QE. Verifique no
   servidor que apenas SP passou a FN e que a falta não entrou na conferência.
5. Antes de salvar ou cancelar, simule outro uso mais recente em percurso
   menor, empate entre percursos no horário mais recente e uso anterior
   ainda aberto. Confira a segunda consulta do histórico e o bloqueio sem
   mutação se a divergência persistir. No mesmo percurso e horário, confira
   o desempate pelo maior item com os estágios anteriores encerrados.
6. Repita com recibo direto e com resposta perdida. Nos dois casos, altere
   a versão entre as [duas consultas de recuperação](../integracao/pendencias-carrinho.md#versão-estável-agrupamento-e-mudanças-de-qe).
   A tentativa permanece pendente até uma revisão estável. Com decisão
   já gravada, a próxima revisão deve fazer somente leituras.

## 7. Resposta perdida, reinício e concorrência

Para simular resposta perdida, interromper a conexão após o envio e antes da
confirmação, com apoio dos logs/proxy de teste. Desligar a rede antes do envio
testa indisponibilidade, mas não comprova recuperação de uma gravação incerta.

1. Enviar registro ou correção e interromper a resposta.
2. Aguardar o fim da espera. O aplicativo deve informar a pendência ou o erro.
3. Reiniciar o app sem limpar seus dados e entrar no mesmo servidor com
   o login, a empresa, o operador e o setor originais.
4. Conferir a resolução automática sem abrir a linha. Interromper também
   a resposta do resolver e usar **Verificar operação** se continuar pendente.
5. Conferir saldos, ocorrência e logs do pedido. Apenas o canal terminado
   em `.resolver` deve receber a foto original após a queda. Testar também
   a decisão negativa, que exige recarregar o contexto antes de novo registro.
6. Após a resposta do resolver, interromper a leitura do saldo ou do carrinho.
   Reiniciar e verificar que a pendência continua bloqueando a linha.
   Com a decisão já salva, confirmar que o coletor consulta o saldo e a
   cobertura sem chamar o resolvedor novamente. Alterar o setor mantendo
   o login e verificar que somente o setor original retoma a tentativa.
   Simular uma QE divergente em outro carrinho, depois uma correção válida
   por outra estação. Liberar apenas após conferir o saldo atual.
   Restabelecer a conexão e conferir o aviso **F9 aplicado** ou **F9 não
   aplicado** com o item correto. Trocar de operador durante a releitura e
   confirmar que o aviso da sessão antiga não é exibido na nova.
7. Antes de tocar em **Entendi**, reiniciar o coletor. Entrar com outro
   login vinculado ao mesmo usuário e conferir que não aparece o aviso.
   Voltar ao login original e conferir o resultado. Tocar em **Entendi**,
   reconectar e confirmar que o aviso não reaparece.
8. Simular conflito `50091` no F9 e no resolvedor. Conferir que o comando
   original continua bloqueando a linha sem gerar outra gravação.
9. Na bipagem, interromper a releitura depois de persistir o recibo SP.
   Reconectar e conferir que apenas consultas são necessárias. Repetir
   com exclusão pelo F8 em outra estação antes de reconectar. Conferir
   o aviso de remoção e a ausência de nova leitura física.

Esperado: pendência durável, mesmo UUID, conteúdo e SessionId originais, sem
reenvio automático ou duplicação. Enquanto inconclusiva, bloqueia coleta da
linha, fechamento e exclusões protegidas no documento. Trocar usuário/servidor
não envia a pendência anterior. Após confirmação, reler os saldos.

Também testar:

- Alteração concorrente após abrir o formulário: revisão desatualizada deve
  gerar recusa `50092`. Tocar em **Recarregar contexto**, conferir o novo
  saldo e o motivo e decidir se ainda cabe uma alteração. Verificar que o
  coletor não reenviou o valor anterior.
- Para uma [exclusão de QE sem resposta](#exclusão-de-qe-sem-resposta),
  preservar a pendência até a comprovação e nunca reinserir a marca como compensação.
- Falha ao atualizar após sucesso: informar a falha da consulta, sem apresentar
  a gravação confirmada como desfeita nem incentivar registro duplicado.

### Casos adicionais de recuperação na V51

Use as [regras de recuperação](../integracao/recuperacao-sp-f9.md) para
conferir as mensagens e os pedidos enviados. Prepare os casos de divergência
em dados sintéticos. Registre o UUID e o item solicitado separadamente do
item da leitura ou da marca.

| Cenário | Resultado esperado |
| --- | --- |
| Alterar o setor do operador entre a consulta e a confirmação do F9 | O servidor recusa o setor desatualizado com `50090`. Atualizar o cadastro antes de iniciar outra operação. |
| Manter uma bipagem em andamento e iniciar o F9 da mesma linha. Inverter a ordem | A ação incompatível aguarda nova decisão do operador. Nenhuma segunda gravação sai enquanto a linha está ocupada. |
| Divergir o total da ocorrência e o da marca QE de outro carrinho do produto | A bipagem falha com `50092`. Conferir que não surgiu uma SP e que o saldo físico permaneceu inalterado. |
| Reiniciar entre a gravação do aviso de recuperação e a baixa da pendência | O aviso do mesmo UUID só fica disponível após concluir a revisão. Confirmar em **Entendi** e verificar que não reaparece. |
| Receber inclusão e total da mesma bipagem remota e interromper a recarga | A tela agrupa os avisos. Se a segunda leitura falhar, reconectar na mesma identidade e conferir o saldo sem reenviar a bipagem. |
| Simular uma pendência SP com soma de verificação divergente | A revisão permanece bloqueada. Preservar os dados para análise, sem enviar o comando alterado. |

### Respostas trocadas, bloqueios e cancelamento pelo ERP

Use um servidor de teste com respostas controladas e documentos distintos
por cenário. Registre as consultas e a quantidade de gravações emitidas.

| Simulação | Resultado esperado |
| --- | --- |
| No canal correto, omitir ou trocar `Session` ou `ResponseIn` no corpo de um recibo, de um erro `50092` ou da resposta do resolvedor | Descartar a resposta. Uma resposta válida ainda pode chegar no prazo original. Sem ela, preservar a tentativa emitida e seu UUID. |
| Na [consulta de sobras do F11](../integracao/recuperacao-f11.md), devolver `true` com lista vazia, códigos repetidos, fora de ordem ou acima de 2147483647 | Manter a edição bloqueada até consulta válida. Repetir com `false` e um carrinho com sobra em outro documento. Só esse carrinho fica bloqueado pelo F11. |
| Trocar uma leitura SP por outra de mesmo valor durante a consulta da cobertura | Mesmo com saldo idêntico, manter a pendência até duas leituras coerentes. |
| Após a emissão de SP ou F9, cancelar a separação no ERP e reconectar sem ter recebido o aviso | Conferir a decisão, o estágio original e a [auditoria SE](../integracao/cancelamento-erp.md#cancelamento-definitivo-e-pendências). O aviso deve distinguir operação aplicada ou impedida. O documento permanece bloqueado. |
| Cancelar pelo ERP durante a última consulta de versão do carrinho | Interromper a confirmação normal. Com auditoria incompleta, manter a pendência. Com as provas integrais, arquivar a tentativa sem anunciar sucesso local. |

### Troca definitiva de setor e encaminhamento

1. Em ambiente de teste, interromper a resposta de um registro F9. Preservar o UUID.
2. Reabrir com o mesmo login e usuário do processo em outro setor. Verificar que a pendência original permanece e que o novo setor não envia a tentativa anterior.
3. Simular a indisponibilidade definitiva do setor original e seguir o [procedimento de suporte](bipagem-f9.md#pendência-sem-recuperação-automática). Conferir se as evidências permitem distinguir uma decisão ausente de uma releitura incompleta, sem apagar dados.
4. Em cenário separado com o setor original autorizado, validar a retomada, a cobertura e a ciência do aviso. Conferir que houve no máximo um lançamento.

## 8. Foco, teclado e scanner

Repetir ao salvar, sair sem salvar e retornar após erro, preferencialmente no
coletor físico além do emulador:

- Modo scan: foco retorna ao campo quando permitido; teclado virtual fechado.
- Modo manual: campo disponível para digitação e preferência de teclado mantida.
- Formulário de falta aberto: leitura não coleta na tela de picking atrás dele.
- Modal aberto: picking não rouba foco nem recebe leitura.

## Validação executada — reabertura da observação (2026-12-07)

**Resultado: aprovado no caso observado**, com o app debug em execução no
emulador Android Medium Phone API 36. Código local do coletor: commit
`8f3ce0668eb0678bf94895ff8795f95267c3afa0`.

| Evidência | Valor observado |
| --- | --- |
| Separação / item solicitado | `295865` / `00011` |
| Produto | `12831` — RET VALV CG125/XL/CB400/450 AZUL MOLA DUPLA PAR -VEDAMOTOR |
| Carrinho | Título do picking `CARRINHO 1003`; contexto do formulário `Carrinho 3` |
| Saldos no formulário | Solicitado `3,0000`, separado `1,0000`, falta atual `2,0000` |
| Resposta real da consulta de correção | Campo `Motivo` presente, valor exato `teste de sstema` |
| Campo Motivo / observação | Mesmo texto preenchido, contador `15/1000` |

Procedimento executado:

1. Abrir a separação e o picking do carrinho existente.
2. No menu de opções, abrir **Produtos Pendentes** e **Alterar falta** da linha.
3. Inspecionar a resposta recebida pelo repositório do app, antes do mapeamento,
   confirmando separação, item, presença de `Motivo` e seu valor.
4. Confirmar visualmente o mesmo texto no formulário.
5. Voltar sem salvar e abrir **Alterar falta** novamente: texto mantido.

A inspeção usou um breakpoint temporário, removido em seguida; a execução foi
retomada. Nenhuma alteração foi salva no formulário e o servidor não foi
alterado durante a verificação. O texto acima reproduz a observação existente,
inclusive sua grafia.

Limites: não houve novo registro, correção gravada ou cancelamento nesse teste.
A versão do servidor em execução, a base, a empresa, a migração e o horário
local exato não foram confirmados nesta coleta de evidências. A tela mostrava
09:39 no emulador, sem confirmação do seu fuso. Este resultado confirma a leitura
e a reabertura dessa linha; não comprova os demais casos do roteiro, execução
em coletor físico ou homologação completa das regras de negócio.

## Evidências e aprovação

Para cada caso, registrar aprovado, reprovado ou não executado, com usuário,
empresa, separação, item, carrinho, horário, saldos antes/depois e mensagem.
Guardar versão/base e, nos casos de duplicidade ou rede, ocorrência, ItemMarca,
UUID e RequestId quando disponíveis, sem incluir credenciais nos registros.

Pendências e falhas devem ter descrição e evidência para reprodução. Testes
automatizados locais não substituem estes testes com servidor e dispositivo.
Este roteiro não libera distribuição ao cliente nem comprova homologação da
cadeia comercial; essa liberação continua dependente do responsável.
