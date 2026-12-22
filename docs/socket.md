# Integração HTTP e Socket.IO do coletor

- [Login e usuários](#login-e-usuários)
- [Consultas e atualizações parciais](#consultas-e-atualizações-parciais)
- [Erros e emergência](#erros-e-emergência)
- [Cancelamento pelo ERP e bloqueio de edição](#cancelamento-da-separação-pelo-erp)
- [Abertura](#abertura-transacional), [F7 e F8](#f7-e-f8-por-setor-em-outro-coletor) e [F11](#recuperação-pelo-f11-do-desktop)
- [Bipagem individual](#bipagem-individual) e [recuperação por UUID](#recuperação-de-sp-e-f9)
- [Salvamento do carrinho](#salvamento-transacional) e [F12 do documento](#f12-do-documento-de-separação)
- [Falta de estoque](#falta-de-estoque-no-exp) e [cancelamento](#cancelamento-de-qe-e-do-carrinho)

O contrato de referência fica em `D:\Developer\Node\expedicao-server\docs`.
Consulte `comunicacao.md`, `socket/protecoes-cliente.md` e `expedicao/regras.md`
para as regras gerais. Confira separadamente a versão implantada e as
migrações de cada base antes de distribuir o coletor.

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

O pedido de gravação usa `Mutation` com um objeto por padrão. Os dois
cancelamentos abaixo usam `singleElementList: true` para enviar uma lista
com um comando. Nas respostas de sucesso, o helper exige uma lista em
`Data` para consultas ou `Mutation` para gravações. Lista vazia é válida
no transporte. Campo ausente ou nulo causa erro. Cada operação ainda
valida seu recibo. Os broadcasts seguem os próprios contratos.

## Login e usuários

Veja `contratos/consulta-http.md` e `http/usuario-consulta.md` no servidor.

- `Usuario` e `LoginApp` são globais. O vínculo é único por
  `CodLoginApp` e `CodUsuario`. O perfil operacional pertence ao
  `CaixaOperador` identificado por `CodEmpresa` e `CodUsuario`.
- O ERP valida a senha antes de gerar o QR. Envie JSON direto ou Base64
  do JSON em UTF-8 com `CodEmpresa` e `CodUsuario` inteiros positivos,
  `NomeUsuario` e `SenhaUsuario`. Preserve maiúsculas e minúsculas e use
  senha de 4 a 20 caracteres. Os campos adicionais do QR antigo continuam
  aceitos. O coletor ignora suas permissões e setores na autenticação.
  O QR contém credenciais reutilizáveis. Evite registrá-lo em logs e capturas.
- O login por QR usa `POST /expedicao/login-app/qr`. O login manual usa
  `POST /expedicao/login-app`. Ambos solicitam `X-Fila: 1`. A confirmação
  do perfil vem de `GET /usuarios` com o par exato e, havendo credencial,
  prova `X-Fila-Refresh` confirmada pelo servidor com `ok`.
  A consulta global `GET /expedicao/login-app` não concede permissões.
- No login manual vinculado, a consulta por `CodUsuario` descobre a
  empresa única. Com mais de uma empresa, o HTTP 409 orienta a usar o QR
  da empresa correta. Só a confirmação assinada do par libera a sessão
  operacional nesse login.
- Conta sem vínculo pode entrar na seleção sem credencial da fila.
  O cadastro comum usa `/expedicao/create-login-app`. Antes do primeiro
  vínculo, o coletor confirma que o perfil está ativo e disponível.
  O `PUT /expedicao/login-app?CodLoginApp=…` envia `CodEmpresa` para validar
  a empresa selecionada e `CodUsuario` para o vínculo global. Uma nova
  consulta confirma o vínculo antes de salvar. Para habilitar a fila,
  faça novo login. Para trocar de empresa, saia e use o QR da outra empresa.
- O perfil por chave exige identificação, vínculo compatível e permissões
  em `S` ou `N`, inclusive a obrigação de escanear a prateleira. Os setores
  aceitam inteiros positivos, zero ou nulo. A sessão não reutiliza
  permissões de outra consulta. Veja [identidade e reconexão](proxima_separacao/regras_negocio_e_implementacao.md#identidade-e-reconexão).
- A lista usa `data: []`. Envie `Offset` em múltiplos de `Limit`, pois o
  servidor ajusta o início da página. O `total` pode ficar limitado a 1500.
  A seleção conta linhas recebidas e avisa sobre itens inválidos. Uma
  página com todas as linhas inválidas gera erro.
- A consulta por chave retorna um objeto em `data` e pode omitir paginação.
  Só HTTP 404 resulta em `null`. Objeto ausente, identidade inválida ou
  código divergente geram `UserApiException` com `INVALID_RESPONSE`.
- Para remover a foto, `copyWith(clearFotoUsuario: true)` envia
  `FotoUsuario: null`. Omitir o campo mantém a foto. A sessão só muda
  após a confirmação do servidor.

## Consultas e atualizações parciais

Consulte `contratos/consulta-socket.md`, `contratos/where.md`,
`contratos/paginacao.md`, `socket/listen.md` e `socket/escuta.md` no servidor.

| Escopo | Critério |
| --- | --- |
| Filtros | `QueryBuilder.buildWhereParams()` gera `Where` como lista de pares `{key, value}`. |
| Separações | `SeparationFiltersController` usa igualdade em `CodSetorEstoque`. Para `DataEmissao`, usa início do dia inclusivo e início do próximo dia exclusivo. Evite `LIKE` nesses filtros. |
| Picking com setor | `PickingItemLoader` mescla `CodSetorEstoque IN (setor,0)` e `CodSetorEstoque IS NULL` para operador com setor positivo, sem `rawWhere` com `OR`. |
| Itens de conferência | O helper exige igualdade com `CodCarrinho` numérico positivo em `conferir.item.consulta` e `conferencia.item.consulta`. |

`allRows()` percorre páginas de 200 registros por padrão. O limite local é
de 200 páginas. Sem limite explícito, o servidor pode devolver apenas 1500
registros. Use ordenação determinística com desempate por chave. O padrão
`ORDER BY (SELECT NULL)` não garante continuidade. Mesmo com ordenação,
alterações concorrentes podem deslocar linhas entre consultas.

`separar.consulta.listen` entrega uma página global de até 20 registros
por padrão. O servidor espera 8 s após cada ciclo, suprime conteúdo repetido
e aumenta a espera em caso de falhas. Mantenha a consulta inicial. A ausência
de uma linha nessa página não indica exclusão.

`SeparationEventCoordinator` mescla o `Data` por `(CodEmpresa, CodSepararEstoque)`.
Remove apenas linhas recebidas que deixaram de atender aos filtros,
preserva `currentPage` e `hasMoreData` e evita nova consulta por evento.
`separar.update.listen` admite esse mesmo formato ou `Mutation` com ou
sem `Session`. Os listeners gerais de CRUD e da lista usam `allEvent: true`.
O cancelamento integral tem tratamento próprio.

### Cancelamento da separação pelo ERP

Durante a validação no ERP, o servidor pode bloquear a separação por até 10 segundos.
O coletor consulta `separacao.cancelamento.consulta` ao entrar no documento,
na reconexão e antes de emitir gravações do documento. Envia `Session` com o
ID do socket, `ResponseIn` e `Where` com dois pares `key`/`value` para
`CodEmpresa` e `CodSepararEstoque`, ambos inteiros positivos. A resposta
`Data` deve conter uma única linha com esses códigos, `Situacao`, `Bloqueado`
(booleano) e `SegundosRestantes` (inteiro de 0 a 10). O aviso
`separacao.cancelamento.listen` é JSON textual com a mesma linha em `Data`,
sem `Session`, `Mutation` ou identificador de operação.

A edição exige uma resposta atual para a empresa e a separação, com
`Bloqueado=false` e `Situacao` igual a `AGUARDANDO` ou `SEPARANDO`.
A regra vale também após expiração, aborto e reconexão e antes de cada envio.
Uma releitura do documento em situação incompatível invalida consultas de
liberação em andamento. A tela permite consultar novamente. A resolução de
pendências por UUID continua disponível sem reenviar a gravação.

O bloqueio suspende a abertura, a edição e o scanner daquele documento na
empresa e no servidor atuais. Invalida também ações que aguardavam envio.
O fim do prazo e o aviso de liberação disparam nova consulta. Só a confirmação
do servidor permite retomar. Em caso de erro ou linha ausente, a edição permanece
bloqueada e o operador pode usar **Consultar novamente**. Nenhuma gravação é
reenviada. Consultas, histórico e resolução de pendências por UUID permanecem
disponíveis. A situação `CANCELADA` prevalece sobre liberações atrasadas.

O início transacional por `separacao.iniciar` passa pela mesma consulta
preventiva que a bipagem e o salvamento. Se uma leitura de código de barras
atravessar um bloqueio, o operador deve bipar novamente. A resposta anterior
não inicia a contagem para incluir o carrinho. A troca de operador, empresa ou
login invalida ações em andamento antes da persistência da nova sessão.

O coletor agrupa avisos repetidos enquanto consulta a reserva. Se a resposta
divergir do último aviso em situação ou bloqueio, a edição permanece suspensa
até a leitura adicional. Repetições confirmadas dispensam outra consulta.
A releitura após finalização remota restringe a edição sem cancelar o prazo
da reserva. A opção de consultar novamente exige a mesma sessão da tela.

Avisos repetidos de bloqueio não reiniciam o prazo. Se uma nova reserva estiver
ativa, a consulta no primeiro vencimento agenda a próxima leitura. Uma situação
desconhecida ou `NÃO LOCALIZADO` impede a liberação. Na reconexão, uma falha
na consulta do documento mantém o scanner suspenso e mostra a opção de nova
consulta. Um cancelamento definitivo recebido na mesma conexão prevalece ainda
que a consulta tenha começado antes do aviso mais recente. Respostas de outra
conexão são descartadas.

Se a consulta impedir o envio de uma falta de estoque, o coletor retira apenas
a pendência criada nessa tentativa. Preserva uma pendência anterior do mesmo
UUID e as tentativas cujo envio já começou e ficou sem resposta confirmada.

A proteção da bipagem começa ao receber os primeiros caracteres, antes da
espera pelo restante do código. Para registrar ou corrigir falta, o coletor
confere a empresa, o login, o operador, o setor e o servidor e descarta a ação
se a separação for bloqueada durante a identificação. Recarregar o contexto
consulta as pendências do operador sem reenviar o lançamento.

Uma liberação recebida durante a consulta de entrada ou expiração inicia nova
leitura. Se outros avisos chegarem durante essa leitura e o resultado ainda
indicar bloqueio ou falha, o coletor agrupa os avisos em uma nova consulta.
Na reconexão, as confirmações locais são fechadas e os avisos de emergência e
de sessão permanecem na tela. A revisão de um cancelamento definitivo só é
considerada concluída quando não há mais pendência no mesmo escopo. Se houver
pendência, um novo aviso permite outra revisão sem repetir a gravação.

Se um aviso de bloqueio chegar após uma liberação confirmada, o coletor
suspende a edição e consulta imediatamente a reserva. Só agenda outra espera
se o servidor confirmar o bloqueio, usando o prazo restante informado. Ao
reabrir uma tela fechada durante a queda de conexão, consulta o documento
pendente de validação e a reserva em paralelo. A edição exige as duas confirmações.

Se houver contagem para incluir o carrinho, o bloqueio interrompe a contagem
e limpa a leitura. Se a abertura já foi enviada, o coletor confere o recibo,
o cadastro, o percurso e o estágio. Mostra a abertura confirmada ou orienta
a conferir o percurso quando o resultado for incerto. O operador deve voltar
à separação para atualizar a lista. A tela interrompida não abre outro carrinho.

O coletor guarda o código de login na pendência local de falta, fora do
comando Socket.IO. A verificação manual exige o login, o operador, a empresa,
o setor e a linha originais no mesmo servidor. Registros antigos sem login
permanecem armazenados e exigem conferência no servidor. O coletor não atribui
essas pendências ao usuário que estiver conectado.

Após o commit, o ERP chama o POST de notificação. O coletor também escuta
`separar.update.listen`. O JSON textual contém `Data` com linhas de
`separar.consulta`, sem `Session` nem `Mutation`. O leitor CRUD ignora
esse envelope. Cada linha `CANCELADA` encerra a edição somente para o par
`CodEmpresa` e `CodSepararEstoque`. Cancelar um carrinho isolado não cancela
o documento.

A lista remove a linha e ignora páginas antigas. Se o cancelamento esvaziar
a página, a busca continua pelo deslocamento das linhas recebidas do servidor.
As telas de itens, inclusão, bipagem, falta e produtos separados ou pendentes
bloqueiam a edição. O cancelamento fecha as confirmações e esperas locais do
documento, preservando avisos de emergência e de sessão.

O coletor confere as gravações antes de emitir, inclusive as que aguardaram
conexão. A exclusão de uma leitura revalida login, empresa, usuário e geração
da sessão após obter a trava. A troca de empresa invalida a edição mesmo
quando o código de usuário se repete.

O aviso do ERP dispara a revisão da pendência do documento. Para tentativas
por UUID sem confirmação, o coletor consulta `.resolver` antes da releitura.
Se a revisão normal não puder concluir, exige a decisão do UUID ou o recibo
já confirmado e relê o documento e o percurso SE original. Ambos devem estar
`CANCELADA` na mesma empresa e sessão, com vínculo exato. Nesse caso, grava
a foto e a decisão em `archived_se_carts` no Hive antes de retirar a tentativa
de `pending_se_carts`. Esse arquivamento não informa sucesso local nem reenvia
o comando. Se faltar uma prova, a pendência permanece. Tentativas legadas sem
UUID continuam sujeitas à revisão original.

Ao reconectar, o coletor relê o documento em edição antes de liberar ações,
mesmo sem percurso ativo. Em caso de falha, use **Consultar novamente**.
A consulta exige a chave exata. O bloqueio por cancelamento prevalece sobre
leituras atrasadas e é descartado na troca de servidor ou operador.

A geração de conferência pelo banco ao finalizar uma separação não emite
`conferir.insert.listen` ou `conferir.item.insert.listen`. Também não há
`conferir.consulta.listen` periódico. Atualize a lista com uma consulta
explícita, sem repetir a inclusão.

### F12 do documento de separação

A tela móvel salva o carrinho. O F12 do **documento** é uma operação
distinta, sem botão local. O caso de uso registrado `SaveSeparationUseCase`
valida a separação, o progresso e o único percurso SE aberto e envia
`separacao.finalizar` com `Session=socket.id`, `ResponseIn` e `Mutation`
com um único objeto. Os campos são `CodEmpresa`, `CodSepararEstoque`,
`CodCarrinhoPercurso`, `CodUsuario` (inteiros positivos) e `Operacao`
(UUID v4 por confirmação). O recibo e o primeiro aviso pós-commit
`separacao.finalizar.listen` acrescentam apenas `Situacao`, com valor
`SEPARADO`, `SEPARADO PARCIAL` ou `PENDENCIA ESTOQUE`.

A consulta `separar.progresso.consulta` retorna `ProcessoSeparacao` como
`S` ou `N`. O F12 manual exige `S`, `Situacao=SEPARANDO` no documento e
no progresso, a mesma origem e código de origem e percurso SE em
`EM SEPARACAO` sem encerramento. Um recibo de outra operação, inclusive
do mesmo usuário, não confirma o comando local.

Os repositórios de documento e de percurso de origem SE rejeitam
`insert` e `update` com essas três situações antes de acessar o socket.
O erro local `SEPARATION_FINALIZATION_REQUIRED` indica o comando
`separacao.finalizar`. O início em `SEPARANDO` e `EM SEPARACAO`
continua disponível.

O coletor bloqueia chamadas simultâneas para o mesmo documento.
Se perder a resposta, consulta `separacao.finalizar.recibo` com
`Where` em lista de pares `key` e `value` para `CodEmpresa` e
`CodSepararEstoque`. Exige `Data` com o recibo da operação e relê
documento e percurso. Um resultado vazio não confirma a operação.
O fechamento automático com QE e os documentos legados continuam
visíveis pelas consultas normais, mesmo sem recibo. Não há reenvio
automático, compensação ou fechamento por CRUD.

Depois de tentar salvar ou cancelar um carrinho SE, mesmo com erro de
resposta, o móvel relê o documento, o percurso exato e o recibo. Também
processa os avisos da própria sessão e das demais. A partir da V26,
quando o último carrinho encerra a separação, o servidor registra o autor
e gera o UUID do fechamento automático. O móvel não gera um segundo F12
nem atribui o fechamento ao operador local. Ao salvar ou cancelar, exige
o recibo V26 se o documento fechar, mesmo sem aviso de F12. Sem recibo,
aceita o par aberto ou, na consulta de histórico, um fechamento coerente
já conhecido como encerrado antes da reconexão.
Se um aviso de F12 chegar antes ou durante a leitura do mesmo documento
e percurso, o recibo deve corresponder à operação, ao autor e à situação
anunciados. A resposta local e o eco do carrinho aguardam o resultado
da leitura mais recente. O cancelamento atualiza itens e carrinhos
sem substituir o documento por uma consulta isolada.

Se a validação falhar, a tela informa se houve confirmação do carrinho
e orienta a recarregar a separação sem repetir a operação. Conferir
o estágio e as leituras físicas não basta para retirar esse aviso.
Um novo aviso pode disparar outra consulta, sem reenviar a gravação.

Ao receber `separacao.finalizar.listen`, o coletor compara o recibo atual com o aviso,
confere empresa, documento, percurso, origem SE e situação e atualiza
lista e detalhe com a releitura. Em CP ou em `PENDENCIA ESTOQUE`,
o percurso deve manter a situação do recibo, mesmo com data e hora
preenchidas pelo servidor. O salvamento exige cadastro `SEPARADO`.
Em CP com documento `SEPARADO` ou `SEPARADO PARCIAL`, a armazenagem
exige cadastro `LIBERADO` para todos os estágios SE separados do percurso,
inclusive aquele só com QE. O cancelamento exige cadastro `LIBERADO`,
estágio `CANCELADA`, físicos CA, ausência das marcas e uma auditoria CP.
Em OB separado total ou parcialmente, aceita
também `EM CONFERENCIA`, `EM ANDAMENTO`, `EM PAUSA`, `CONFERIDO`,
`EM EMBALAGEM`, `EMBALANDO`, `EMBALADO`, `EM ENTREGA`, `ENTREGUE`
ou `FINALIZADA` no percurso sem alterar o documento. A recuperação após reconexão
relê os documentos da lista e do detalhe pelo percurso SE único, mesmo
quando nenhum aviso chegou. O coletor lê todas as páginas de percursos,
descarta apenas os de situação `CANCELADA` e exige um único percurso
restante. Situação desconhecida não equivale a cancelamento.
O limite de 16 contextos em memória vale
apenas para avisos recentes.

Antes de enviar o salvamento ou cancelamento SE, o coletor grava no Hive
uma pendência por servidor, operador, empresa e documento. A confirmação
vale apenas na sessão em que foi preparada. Se a conexão ou o operador
mudar antes da emissão, o coletor exige nova confirmação e apaga somente
a pendência que comprovadamente não chegou à emissão. A partir da tentativa
de emissão, uma resposta incerta exige releitura. A bipagem também verifica
o operador e a sessão original antes de gravar.

A restauração
da sessão, o login e cada reconexão iniciam a recuperação mesmo sem telas
de separação abertas. A troca de operador ou servidor invalida consultas e
avisos anteriores. Se a conexão mudar durante um envio ou uma releitura,
o coletor aguarda o término e consulta a pendência na sessão mais recente.

Para salvar e cancelar, a quantidade recebida como texto decimal mantém
até 14 dígitos inteiros e quatro casas decimais. A soma e a comparação
usam inteiros escalados por 10.000. O F12 e a foto local usam texto com
quatro casas. O servidor precisa preservar esse texto desde o SQL, pois
o coletor não consegue recuperar casas já arredondadas na origem.

A recuperação verifica o histórico, cadastro, leituras de todas as páginas,
progresso, documento, percurso, recibo e auditoria aplicável. Antes de uma
nova confirmação, o estágio precisa ser o último uso. Na recuperação de
um estágio encerrado, aceita reutilização SE ou CO somente se o uso posterior
começar depois do encerramento original e o cadastro corresponder ao uso
mais recente. Se o último estágio SE estiver separado, o coletor consulta
o progresso do documento desse estágio. Exige cadastro LIBERADO em CP
separada integral ou parcialmente e SEPARADO nos demais casos válidos.
Mesmo sem reutilização, o encerramento deve ter horário válido e não pode
anteceder a abertura. Horários simultâneos entre usos, sobrepostos ou inválidos mantêm o
bloqueio. Os itens e a auditoria continuam vinculados ao estágio original.
Mesmo após resposta de sucesso, o coletor compara item, produto, unidade,
quantidade exata, separador, situação esperada e a sessão da leitura
quando presente na foto. Fotos antigas sem `SessionId` continuam válidas.
No cancelamento, cada físico deve estar em CA e cada QE deve ter sido
removida. Divergências mantêm a pendência para nova consulta.

O coletor gera um UUID v4 em `Operacao` por confirmação de salvamento ou
cancelamento e persiste o identificador com `VersaoEdicao` e a foto antes
do envio. Para uma tentativa com UUID sem confirmação, primeiro chama
`separacao.carrinho.salvar.resolver` ou `separacao.carrinho.cancelar.resolver`
na sessão atual. Envia `Session=socket.id`, `ResponseIn` e uma única linha em
`Mutation` com `CodEmpresa`, `CodSepararEstoque`, `CodCarrinhoPercurso`,
`CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario` e `Operacao`. A resposta
repete essa identidade e acrescenta apenas `Aplicada` booleana. A comparação
do UUID ignora maiúsculas. Não há aviso de resolução.

Sob a trava do comando, o servidor confirma a execução ou bloqueia
definitivamente a execução tardia daquele UUID. Com `Aplicada=true`, a
releitura precisa confirmar a ação, o autor e a foto original ou provar
a reabertura do salvamento por F6. Com `Aplicada=false`, outra sessão
pode ter encerrado o estágio, inclusive com o mesmo operador. O coletor
valida esse fechamento sem atribuir sucesso à tentativa local. Falta de
resposta, conflito de identidade ou resultado inválido da resolução
mantêm o bloqueio. Recibos já confirmados e pendências antigas sem UUID
seguem diretamente para a conferência dos dados.

Se a resolução imediata comprovar o UUID aplicado e a releitura for válida,
o coletor confirma a operação mesmo após perder a resposta original.
Somente após o bloqueio definitivo do UUID, a revisão aceita inclusão,
correção ou retirada remota de QE com leituras estáveis e sem duplicidade
por produto e unidade. Em estágio aberto, uma foto alterada exige versão
nova e estável. No cancelamento, data e hora da auditoria CP devem coincidir
com o estágio, inclusive para o próprio operador. Um uso posterior CO
agrupado exige cadastro LIBERADO e agrupador positivo distinto do carrinho.

Para salvar e cancelar com UUID, consultar `separacao.carrinho.edicao` com as
cinco chaves e `Recuperacao=S` antes e depois da revisão. Exigir o eco exato
e a mesma `VersaoEdicao`. O servidor verifica as marcas QE, as ocorrências
e a demanda inclusive com outro carrinho aberto. Mesmo com UUID aplicado,
reler itens, auditoria, cadastro e histórico do estágio encerrado. Servidor
sem a consulta atualizada mantém a pendência bloqueada.

Os avisos `conferencia.carrinho.agrupar.listen` e
`conferencia.carrinho.desagrupar.listen` acionam a revisão das pendências
das origens e do destino na empresa e sessão do operador, inclusive entre
telas. Antes de aguardar a sessão, marcar as revisões em curso dos carrinhos
afetados para nova leitura, inclusive na reconexão. Para CO em AGRUPADO ou
CONFERIDO exigir `VinculoCOValido=S` e comparar também `CarrinhoAgrupador`
nas duas leituras. Um destino pode continuar recebendo outras origens após
um desagrupamento. CONFERIDO exige ausência de vínculo ativo como origem.

O servidor compara o saldo físico gravado com a soma exata de SP e FN
de todos os estágios válidos do documento. Divergência mantém a pendência.
Os avisos `separacao.falta.registro.listen` e `separacao.falta.correcao.listen`
trazem Session, ResponseIn e uma Mutation com CodEmpresa, CodSepararEstoque,
Item e Operacao. Revisar por documento também em `separacao.item.delete.listen`
com situação QE. Avisos repetidos são deduplicados por geração de conexão.
O aviso apenas inicia uma leitura. A decisão continua dependendo do UUID
de fechamento e das provas atuais do servidor.

A recuperação nunca reenvia o fechamento. Uma resposta perdida com estágio ainda aberto só libera uma nova
confirmação manual se o estado permanecer coerente. Uma rejeição definitiva
como `50090` ou `50092` descarta a pendência e dispara releitura. Se a
pendência continuar incerta, `CART_PENDING` impede novo fechamento,
bipagem, exclusão física e registro, correção ou exclusão de QE no mesmo
documento. Uma edição em curso também impede o fechamento concorrente.
Os dados ficam no dispositivo e não sobrevivem à limpeza do armazenamento
local.

### F12 do documento de conferência em outro coletor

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

### F10 e cancelamento de conferência em outro coletor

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

## Erros e emergência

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

Após uma gravação sem resposta, consulte o estado persistido antes de
decidir o próximo passo. O UUID de resposta e a deduplicação de consultas
iguais no servidor não garantem uma única gravação. A operação transacional
do carrinho tem evento específico. Não acrescente `transacao: true` ao CRUD.

`ServidorEmergenciaService` escuta `servidor.emergencia.listen` com
`allEvent: true`. O evento traz `Data` sem `Session`. A tela exibe
`Mensagem` diretamente. Com `Acao=nenhuma`, a conexão permanece ativa.
Com `Acao=desconectar`, o coletor bloqueia consultas, gravações e reconexão
automática. O picking cancela a espera e a fila de ressincronização,
sem reenviar operações em andamento. O usuário pode reconectar pelo diálogo
de sessão encerrada. O coletor não chama o endpoint interno de emergência.

## Abertura transacional

Atualize o servidor antes do mobile. Para iniciar um documento em
`AGUARDANDO`, envie `separacao.iniciar` com a sessão atual, `ResponseIn`
exclusivo e uma linha em `Mutation` com `CodEmpresa`, `CodSepararEstoque`,
`CodUsuario` e `CodSetorEstoque`. Setor zero é exclusivo da abertura manual
sem setor. A fila automática sempre exige setor positivo. A resposta repete
as quatro chaves e inclui `CodCarrinhoPercurso` positivo e `Situacao` igual a
`SEPARANDO`. Confira o documento e o percurso por leitura antes de prosseguir.
Em perda da resposta, não reenvie o comando automaticamente.

O fluxo se aplica ao percurso de separação (`SE`), inclusive quando o
documento vem de orçamento (`OB`) ou compra (`CP`). A conferência (`CO`)
mantém seu fluxo. O início do percurso continua separado da abertura.

1. Confirme carrinho ativo e `LIBERADO`, documento `SEPARANDO` e um único
   percurso ativo da empresa e da separação. Confira também o vínculo do operador.
2. Consulte `separacao.carrinho.contexto` com `Where` contendo apenas
   `[{"key":"CodEmpresa","value":1},{"key":"CodCarrinho","value":3}]`,
   com os códigos reais. Exija uma linha em `Data` com os dois códigos
   correspondentes e `VersaoCarrinho` de 64 caracteres hexadecimais maiúsculos.
3. Na mesma sessão, envie `separacao.carrinho.abrir` uma vez. A lista
   `Mutation` contém um objeto com `CodEmpresa`, `CodSepararEstoque`,
   `CodCarrinho`, `CodCarrinhoPercurso`, `CodUsuario` (inteiros positivos)
   e a versão intacta em `VersaoCarrinho`. O servidor valida o negócio,
   resolve o estágio, o usuário e o horário e grava a reserva e o estágio juntos.
4. O recibo em `Mutation` contém uma única linha com os quatro códigos de
   identificação, sem `CodUsuario`, mais `ItemCarrinhoPercurso` (cinco
   dígitos diferentes de `00000`) e `Situacao=SEPARANDO`. Confira o cadastro,
   o documento, o percurso, o estágio exato, o operador e o último uso antes
   de entrar no picking. A atualização da lista só pode abrir esse estágio.

Em `50090`, confira situação, vínculo e permissões. Em `50092`, confira o
histórico e a versão. Após timeout, reconexão ou recibo divergente, releia
o estado e recarregue a separação. Mesmo com estágio aberto, a releitura
isolada não confirma a autoria do comando. O mobile não repete a gravação,
não usa CRUD como alternativa e exige nova leitura para outra inclusão.

Os eventos pós-commit `separacao.carrinho.abrir.listen` e
`separacao.carrinho.reabrir.listen` trazem o recibo compacto. O coletor
relê o estágio e o documento para atualizar as telas. Só o desktop envia
a reabertura por F6.

No F6, o servidor volta os físicos do estágio de `FN` para `SP` na mesma
transação, sem alterar `QE`, `CA`, quantidades ou autoria. O móvel exige
um aviso com sessão, identificador de resposta e os seis campos do recibo.
Consulta todas as páginas do histórico do carrinho e só atualiza as telas
se o estágio anunciado for o último uso inequívoco, com carrinho ativo,
sem dados de finalização e com estágio e documento em `SEPARANDO`.
Se uma das consultas falhar, descarta o resultado parcial.

O móvel exige a V27 do servidor. O picking e a lista editável revalidam o
estágio ao entrar, reconectar ou receber alteração. A consulta
`separacao.carrinho.edicao` recebe no `Where` empresa, separação, carrinho,
percurso e item do estágio. O servidor confere cadastro, documento, percurso
e todas as leituras do estágio. Um físico `FN` residual impede edição,
salvamento e cancelamento. Um setor sem saldo pode voltar ao picking se
houver uma leitura `SP` ou `QE` do estágio no setor ou sem setor definido.
As permissões de edição, salvamento e exclusão continuam independentes.

A consulta devolve `VersaoEdicao` com 64 dígitos hexadecimais maiúsculos.
O coletor compara a versão antes e depois de carregar os itens e após o
diálogo. O servidor volta a compará-la na transação. Uma nova reabertura
muda a versão mesmo se todos os itens forem iguais. Em conflito, confira o
estado e confirme de novo. O móvel não converte itens nem repete comandos.

Na recuperação de salvamento, o coletor consulta a mesma chave com
`CodUsuario` e a versão persistida em `VersaoAnterior`. Somente
`Reaberto=true` comprova que o F6 sucedeu o salvamento daquela versão
pelo operador, mesmo se os itens já mudaram. A prova não vale para
cancelamento. Uma resposta sem o booleano `Reaberto` mantém a pendência.
Com `false`, continuam as verificações de foto, estado e autoria. Uma
confirmação anterior sem versão permanece bloqueada se o estágio estiver aberto.

Com `true`, o coletor ainda valida o ciclo atual. Se estiver aberto,
exige uma versão diferente da anterior e estável durante a releitura
dos itens e do histórico. Se outro operador já salvou ou cancelou após
o F6, confere o encerramento atual e a auditoria aplicável. A prova do
ciclo anterior permite que o novo ciclo tenha leituras diferentes.

## F7 e F8 por setor em outro coletor

O desktop executa as duas ações e consulta os recibos por UUID em caso
de perda de resposta. O móvel acompanha os avisos após o commit e não
envia comandos de lote nem consulta os recibos do emissor.

| Ação | Canal recebido | Contagem de linhas |
| --- | --- | --- |
| F7 adiciona os saldos positivos permitidos como SP | `separacao.carrinho.separarTudo.listen` | `ItensAdicionados` |
| F8 remove todas as SP permitidas do estágio exato | `separacao.carrinho.reconferirTudo.listen` | `ItensRemovidos` |

O servidor resolve o setor do operador do processo por empresa em
`CaixaOperador`. Só há restrição entre setores positivos diferentes.
Setor nulo ou zero de qualquer lado permite a operação. O F8 preserva
QE, CA, outros setores restritos e outros estágios. O estágio permanece
aberto. O desktop consulta a versão de edição antes de montar a lista.
O F8 exige `VersaoEdicao` e o F7 admite comandos legados sem versão.

O aviso exige `Session`, `ResponseIn` e uma única linha em `Mutation` com
`CodEmpresa`, `CodSepararEstoque`, `CodCarrinhoPercurso`, `CodCarrinho`,
`ItemCarrinhoPercurso` (cinco dígitos, diferente de 00000), `CodUsuario`,
`Operacao` (UUID v4) e a contagem inteira positiva do canal.
Não inclui `Situacao`, `Itens` ou `VersaoEdicao`.

O móvel deduplica por ação, empresa e operação. O aviso invalida o saldo
antes da consulta do documento, inclusive se vier de outro setor ou de
outro carrinho da mesma separação. O detalhe relê itens e carrinhos.
A bipagem mantém o carrinho selecionado e só libera a edição após reler
seu estágio e os itens. A lista de produtos separados relê as leituras
do carrinho afetado. Um aviso durante a carga exige nova leitura.
A contagem do aviso não altera quantidades locais. Avisos de F6, F7,
F8, salvamento ou cancelamento disparam a revisão da pendência do
documento, se houver. Avisos durante uma revisão invalidam a leitura
em curso e são agrupados para nova consulta. Isso também vale para o
eco da própria gravação. Na reconexão, a recuperação abrange todas as
pendências do operador e servidor atuais, mesmo sem aviso. Nenhuma
dessas consultas reenvia a mutação.

A validação do código de barras e o aviso de setor concluído incluem
produtos com setor zero ou nulo. Operadores sem setor não recebem aviso
de conclusão de um setor específico. Na sincronização do detalhe, itens
e carrinhos são publicados juntos. Uma consulta superada é descartada e
uma falha mostra a opção de recarregar a separação.

A lixeira recusa confirmações da lista anterior. Antes de excluir uma SP,
o coletor compara a leitura escolhida com a linha atual, incluindo estágio,
produto, unidade, quantidade exata, separador, sessão, data e hora. O
servidor repete a comparação na transação de exclusão. A V28 reserva
os números de SP e QE removidas. A geração de novos números também
consulta as marcas de quebra registradas no histórico de faltas.

Em estágio aberto, o coletor relê todas as páginas entre duas consultas
da mesma versão atual, mesmo quando as leituras coincidem com a pendência
versionada. Inclusões ou remoções de SP exigem versão diferente da enviada.
Pendências legadas sem versão exigem coincidência das leituras ativas.

Se outra sessão salvar ou cancelar o estágio após F7/F8, o coletor pode
encerrar a pendência versionada sem confirmação e sem atribuir sucesso
local. Valida documento e percurso, confere as leituras finais e relê
histórico, cadastro e auditoria. No cancelamento, autor, data e hora da
auditoria devem coincidir com o encerramento. Divergências nas leituras
mantidas, versões instáveis ou evidências incompletas mantêm o bloqueio.
Não há reenvio automático.

As listas completas usam `allRows()` com ordenação estável e páginas de 200.
Na lista de produtos separados, apenas SP e FN de estágio não cancelado
somam quantidade física. O total geral e o de cada separador usam inteiros
escalados e preservam quatro casas decimais. CA e QE continuam visíveis no histórico. O saldo
do documento depende da consulta do servidor que exclui estágios cancelados.

## Bipagem individual

A bipagem individual usa exclusivamente `separacao.item.bipar`. O coletor valida
o estágio SE aberto e persiste no Hive a operação UUID v4 antes da emissão.
A lista `Mutation` contém uma linha com `CodEmpresa`, `CodSepararEstoque`,
`CodCarrinhoPercurso`, `CodCarrinho`, `ItemCarrinhoPercurso`, `CodUsuario`,
`Operacao`, `CodProduto`, `CodUnidadeMedida` e `Quantidade` textual com quatro
casas decimais. O recibo repete a linha com o `Item` gerado pelo servidor.
O coletor aceita códigos positivos até 2147483647 e unidade de 1 a 6
caracteres sem espaços nas extremidades nem caracteres de controle. Uma
recusa explícita INVALID_PAYLOAD na emissão encerra a tentativa inválida.

### Recuperação de SP e F9

Consulte a [matriz de decisões e testes](separacao/bipagem-f9.md) e o [procedimento para pendências bloqueadas](separacao/bipagem-f9.md#pendência-sem-recuperação-automática).

| Situação | Como prosseguir |
| --- | --- |
| Envio sem decisão confirmada | Usar o canal original com sufixo `.resolver`, a mesma operação e os dados originais. Renovar `Session` e `ResponseIn` no envelope. Preservar o `SessionId` enviado no F9. |
| `Aplicada=true` | Conferir o estado atual. Outra estação pode ter removido a leitura ou corrigido a falta depois da gravação. |
| `Aplicada=false` | O servidor impede a execução tardia desse UUID. Reler os saldos antes de aceitar uma nova decisão do operador. |
| Decisão persistida e releitura incompleta | Manter a pendência e repetir apenas as consultas. Conferir a cobertura das marcas QE tanto para SP quanto para [F9](#gravação-sem-resposta). |
| Aviso de recuperação pendente | Conferir a separação e o item. Reconhecer o resultado em **Entendi**. |

**Integridade da bipagem.** Uma foto inválida permanece bloqueada em `pending_se_scans` para revisão.
O coletor confere a versão e a soma de verificação da foto e da decisão.
Pendências antigas válidas sem esses campos passam pelo resolvedor do UUID,
mesmo quando já têm decisão local. Nenhum desses caminhos repete a escrita.
Pendências com login divergente ou sem identificação do login original
permanecem bloqueadas para conferência. Não atribuir uma tentativa de versão
antiga ao login atual apenas pela coincidência do usuário do processo.

**Atualização entre coletores.** Os avisos remotos de inclusão SP e de atualização de saldo com a mesma
sessão e ResponseIn provocam uma única recarga por empresa e separação.
Após falha, o coletor tenta reler uma vez e guarda em memória a atualização
para a reconexão ou a próxima abertura da tela na mesma identidade.
As telas de itens, picking e produtos separados confirmam a recarga. Uma
leitura adiada, substituída ou com erro não confirma o saldo.

**Concorrência.** O F9 exige exclusividade na linha da demanda desde o início da operação
até a releitura. As bipagens da linha podem usar a fila enquanto não houver
F9 em curso. Uma ação incompatível exige nova confirmação do operador.
Os avisos de recuperação só podem ser apresentados e reconhecidos após
a baixa da pendência do mesmo UUID, inclusive se o aplicativo reiniciar
entre a gravação do aviso e a baixa.

**Conferência do saldo.** Na revisão SP, o coletor soma as leituras físicas
do estágio e consulta `separacao.falta.cobertura` pelo item solicitado e pelo
setor do operador atual. Para o produto único da bipagem, o servidor compara
o físico da demanda com a soma de SP e FN em todos os estágios válidos.
A consulta também verifica a autoria e o vínculo das marcas QE. Ela permanece
disponível com o F9 desligado. Instale o servidor atualizado antes do coletor.

O recibo SP ou a decisão do resolvedor fica no Hive até confirmar a linha
da demanda, o saldo e a leitura no estágio exato. Se a consulta falhar após
persistir a decisão, a recuperação repete somente a leitura. Antes de baixar
a pendência, o coletor aguarda a confirmação das grades abertas e do documento.
Na bipagem em andamento, o picking aplica o saldo exato da linha e mantém
na prévia apenas as próximas leituras da fila. Na reconexão, a grade é relida
por inteiro. Uma falha mantém o UUID e a decisão para nova consulta. O aviso distingue uma bipagem aplicada,
não aplicada, encerrada ou removida posteriormente.

Se faltar decisão após queda, reinício ou reconexão, `separacao.item.bipar.resolver`
recebe os mesmos dez campos na sessão atual do operador original. A decisão
`Aplicada` exige o item gerado ou, quando falsa, item nulo e bloqueio da
execução tardia. O coletor relê estágio, saldo e leituras. Falha de consulta
mantém a pendência isolada por servidor, empresa, operador e documento.
Uma leitura removida posteriormente não é recriada. A resolução não repete a
bipagem. Use uma versão do servidor que ofereça os comandos e os resolvers.

### Exclusão física e saldo

A exclusão física envia apenas `separacao.item.delete` com a leitura SP.
O servidor recalcula `QuantidadeSeparacao` sob trava na mesma transação.
O coletor relê a linha por empresa, documento, produto e unidade e confere
o item. A tela usa o saldo retornado pelo servidor, preservando na prévia
as leituras ainda na fila. O `SeparateItemRepositoryImpl` permite apenas
`separar.item.select`. Inserir, atualizar ou excluir a linha do pedido
falha com `READ_ONLY` antes de acessar o socket, inclusive para saldo zero.

Os testes de integração usam uma linha já preparada no servidor isolado
de teste (empresa 1, separação 999999, item 00001, produto 1, unidade UN).
O destino padrão é `localhost:3001`. Use `--dart-define=TEST_SOCKET_PORT=<porta>`
para apontar para outra porta local e `--dart-define=TEST_SECTOR=<setor>`
para informar o setor cadastrado do usuário de teste (padrão zero). Reserve a linha para a suíte, sem
bipagens concorrentes. O teste do repositório usa o estágio SE 00001 do
percurso 1 aberto para o separador 1. Os cenários de bipagem do caso de
uso também usam 00005, 00011 e 00012. Os testes consultam o saldo após
inserir e excluir SP. A limpeza exclui apenas as leituras do próprio teste.

Em falha ou timeout, confira o saldo e as leituras do estágio. Uma leitura
idêntica sem recibo não comprova sucesso. O aplicativo não repete a mutação
nem tenta compensá-la. O cancelamento integral usa o comando do carrinho.
A exclusão de QE continua no fluxo versionado descrito abaixo.

## Recuperação pelo F11 do desktop

O mobile observa `separacao.carrinho.recuperar.listen` e
`separacao.carrinho.recuperar.itens.listen`. Valida o recibo com origem e
destino, descarta repetições do UUID e usa a mesma atualização do F7 e F8
para reler carrinhos, itens e saldos do documento, inclusive nos outros
setores. O aviso contém o resultado histórico da operação. A tela usa as
leituras atuais do servidor.

O servidor precisa oferecer `separacao.carrinho.recuperar.bloqueios`.
A consulta envia `Session`, `ResponseIn` e `Where` com `CodEmpresa` e
`CodSepararEstoque` inteiros positivos. Exige uma linha em `Data` com as
mesmas chaves, `FechamentoBloqueado` booleano e `CarrinhosBloqueados` como
lista de inteiros positivos distintos. Resposta ausente, inválida ou
divergente suspende a edição afetada até nova consulta válida.

Ao entrar na edição do carrinho, voltar ao aplicativo, reconectar, receber F11 ou consultar
novamente, o aplicativo confere as sobras. Repete a consulta antes de
abrir, editar, registrar ou corrigir falta, salvar, cancelar ou fechar.
Quando a leitura física só identifica o estágio e há carrinhos bloqueados,
confere empresa, documento, origem SE, percurso e estágio antes de decidir.
A lista pode incluir um carrinho com sobra de outro documento. Apenas o
indicador de fechamento impede o F12 do documento por esse motivo.
Consultas, textos, resolução de UUID e demais carrinhos continuam disponíveis.

A ciência ocorre no desktop e não emite aviso. Após a revisão, toque em
**Consultar novamente**. A liberação exige também as validações do operador e
do cancelamento pelo ERP. O mobile não executa o F11 nem reenvia gravações.

## Salvamento transacional

**Implante o servidor com o evento de salvamento antes do coletor.**
A implementação é posterior à 1.1.40. Confira `docs/socket/salvamento-carrinho.md`
no servidor. Essa mudança não exige uma migração adicional à cadeia
já prevista. O coletor não volta às gravações individuais em caso de erro.

O [repositório](../lib/data/repositories/cart_save_repository.dart) envia
uma única mutação em `separacao.carrinho.salvar` com `CodEmpresa`,
`CodSepararEstoque`, `CodCarrinho`, `CodCarrinhoPercurso`,
`ItemCarrinhoPercurso`, `CodUsuario`, `Operacao`, `VersaoEdicao` e `Itens`. A lista inclui todas as
páginas de SP e QE, sem CA. Cada registro contém `Item` da leitura ou
marca, `CodProduto`, `Situacao` e `Quantidade` positiva em texto decimal
com quatro casas. Os itens do estágio e das leituras têm cinco dígitos.

No picking e na lista de carrinhos, o coletor carrega todas as páginas
antes da confirmação. O diálogo mostra quantas leituras físicas e marcas
de falta serão enviadas. Se outra sessão alterar os itens durante a
confirmação, o pedido conserva a lista original. Em `50092`, releia os
dados e peça nova confirmação.

Antes de salvar ou cancelar o carrinho inteiro, o coletor consulta o
[histórico de uso](../lib/domain/services/cart_stage_history.dart) por empresa
e carrinho, incluindo outros documentos e estágios encerrados. O último uso
é definido pela data e hora de início. Em empate no mesmo percurso, prevalece
o maior item de cinco dígitos. O coletor repete a consulta uma vez se não
identificar o estágio selecionado. Persistindo empate entre percursos no
último horário, outro uso aberto, dados inválidos ou vínculo divergente,
interrompa a operação e confira o histórico. A reabertura por F6 é do desktop.

O recibo único deve repetir as cinco chaves do carrinho, `CodUsuario` e `Operacao` e indicar
`Situacao=SEPARADO`. O evento `separacao.carrinho.salvar.listen` dispara
a releitura do estágio, documento, percurso e recibo em todas as sessões. Não deduza
o encerramento do documento a partir da situação do estágio.

| Retorno | Verificação |
| --- | --- |
| 50090 | Operador, vínculo, destino e situação do documento ou percurso |
| 50091 | Demanda, físicos e faltas do documento |
| 50092 | Histórico e itens alterados. Reabrir e confirmar novamente |
| Sem resposta ou recibo divergente | [Recuperação sem reenvio](separacao/auto-save-implementation.md#falha-ao-salvar) |

## Falta de estoque no exp

Consulte `socket/falta-estoque-cliente.md` no servidor e o
[roteiro manual](separacao/falta-estoque-teste-manual.md). A
[validação no emulador](separacao/falta-estoque-teste-manual.md#validação-executada--reabertura-da-observação-2026-12-07)
cobre a reabertura da observação em 07/12/2026.

### Pré-requisitos por operação

O acesso à tela e à rota exige debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`.
Conferir também a versão instalada do servidor e a linhagem da base.
Os marcos abaixo indicam quando cada recurso entrou no contrato. Para o
código atual, verificar em todas as instâncias os canais de recuperação
da V51 e a consulta de cobertura, inclusive após uma reconexão.

| Operação | O que conferir no servidor |
| --- | --- |
| Bipar e recuperar SP ou F9 | V000051, `separacao.item.bipar`, os três [resolvedores](#recuperação-de-sp-e-f9) e `separacao.falta.cobertura`. |
| Registrar e corrigir | Eventos de falta habilitados e contrato de correção V000015 ou equivalente. Na linhagem Estacao V9 limpa, V000016 habilita o contrato sem exigir V000014 e V000015. |
| Registrar e corrigir compra (`CP`) | O servidor verifica também a V000018 e seu checksum na consulta e na gravação. Em caso de `50090` por migração ausente, inválida ou pendente, solicitar revisão do histórico da base. |
| Cancelar o carrinho | [Cancelamento integral](#cancelamento-de-qe-e-do-carrinho) desde a V000019 e resolução por UUID da V000029, inclusive sem QE. |
| Salvar o carrinho | [Salvamento transacional](#salvamento-transacional), fechamento automático da V000026 e resolução por UUID da V000029. |

### Registro e correção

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
Confira o [cálculo do saldo e avanço](separacao/picking-implementation-analysis.md#saldo-e-avanço)
e o [fechamento do carrinho](separacao/auto-save-implementation.md).
A decisão final sobre fechamento e conferência cabe ao servidor.

### Gravação sem resposta

O [caso de uso](../lib/domain/usecases/stock_shortage/stock_shortage_use_case.dart)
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

<a id="cancelamento-no-servidor-1140"></a>

### Cancelamento de QE e do carrinho

Confira `socket/cancelamento-carrinho.md` e os [pré-requisitos atuais](#pré-requisitos-por-operação).
A homologação em cópia da Copecal não comprova implantação em outras bases.
O cancelamento integral exige o evento transacional mesmo sem faltas.

Antes da confirmação, valide o estágio SE aberto e consulte todas as páginas
dos itens do carrinho. Para cada QE, identifique uma única linha solicitada
por empresa, separação, produto e unidade. Consulte o contexto de correção
pelo item solicitado e confira `ItemMarca`, total, autoria, carrinho, percurso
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
Com a função de falta
desativada, só é possível cancelar carrinho sem QE. Nenhuma falha autoriza
substituir a operação por gravações avulsas.

Exija recibo único do carrinho com as cinco chaves, `CodUsuario`, `Operacao` e situação `CANCELADA`.
Releia estágio, carrinho, itens, documento e auditoria CP do percurso
e estágio originais. O carrinho físico pode já estar em outro uso.
Para cada leitura SP anterior à confirmação, confira a mesma chave
em CA, com produto, unidade, separador e quantidade preservados. A ausência
de itens ativos por si só não comprova o cancelamento. Uma leitura ausente
ou divergente exige revisão mesmo com auditoria.
Em todas as sessões, [CartCancellationEvents](../lib/data/services/cart_cancellation_events.dart)
deduplica avisos de salvar e cancelar por ação, empresa e UUID.
Avisos legados de seis campos continuam identificados por sessão, resposta,
empresa, documento, percurso, estágio e carrinho. A atualização das telas usa os dados relidos.

Em `[50092]`, erro ou perda de resposta, releia o estado e mantenha o aviso
original mesmo se a consulta falhar. Se o estágio continuar aberto sem
auditoria, exija nova confirmação. Em divergência, solicite revisão.
A resolução do UUID da falta é independente dos dois cancelamentos.
Nunca reinsira uma QE como compensação.

Confira os [testes do caso de uso](../test/domain/usecases/cancel_cart/cancel_cart_usecase_test.dart),
[confirmação](../test/ui/widgets/cart_cancel_confirmation_dialog_test.dart),
[atualização da tela](../test/domain/viewmodels/separation_items_viewmodel_test.dart)
e [evento remoto](../test/data/services/cart_cancellation_events_test.dart).
