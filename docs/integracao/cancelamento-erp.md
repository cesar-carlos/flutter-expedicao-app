# Cancelamento da separação pelo ERP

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
liberação em andamento.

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

## Avisos concorrentes e expiração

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
se o servidor confirmar o bloqueio, usando o prazo restante informado.

### Retorno do aplicativo e reconexão

Ao voltar do segundo plano, mesmo no mesmo socket e fora do carrinho, o
coletor suspende a edição até consultar novamente o bloqueio do ERP.
Ao reconectar, relê o documento em edição, mesmo sem percurso ativo.
Ao reabrir uma tela fechada durante a queda, consulta o documento e a
reserva em paralelo. A edição exige as duas confirmações na mesma sessão.
Se a consulta falhar, use **Consultar novamente**. A troca de servidor ou
operador descarta o bloqueio da sessão anterior e exige nova validação.

## Abertura e falta em andamento

Se houver contagem para incluir o carrinho, o bloqueio interrompe a contagem
e limpa a leitura. Se a abertura já foi enviada, o coletor confere o recibo,
o cadastro, o percurso e o estágio. Mostra a abertura confirmada ou orienta
a conferir o percurso quando o resultado for incerto. O operador deve voltar
à separação para atualizar a lista. A tela interrompida não abre outro carrinho.

Para verificar uma falta interrompida, siga as
[regras de identidade e recuperação](recuperacao-sp-f9.md#sequência-de-recuperação).

## Cancelamento definitivo e pendências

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

O aviso do ERP dispara a revisão da pendência do documento. Confira a
decisão da tentativa de [salvar ou cancelar](pendencias-carrinho.md#resolução-do-uuid-e-autoria)
ou de [bipagem e F9](recuperacao-sp-f9.md#sequência-de-recuperação).
Um cancelamento recebido durante a última consulta de versão também
interrompe a revisão normal.

### Provas comuns do cancelamento integral

1. Confira a empresa, a separação e a situação `CANCELADA` no cabeçalho
   de `separar.select`. Exija o percurso SE original em `carrinho.percurso.select`
   e o estágio original em `carrinho.percurso.estagio.select`, ambos cancelados.
   Confira origem, documento, carrinho, item do percurso e autor da abertura.
   O início do estágio deve ser anterior ou igual ao fim, e o fim não pode
   ser posterior à auditoria SE. Exija também o autor do encerramento.
   O cadastro atual pode pertencer a um uso posterior.
2. Consulte `expedicao.cancelamento.select` pela empresa, origem `SE` e
   código do documento. Exija um único registro sem item, com código,
   motivo e autor positivos. Motivo, autor, data e hora precisam coincidir
   com o cabeçalho. Rejeite códigos fracionários e datas inexistentes.

### Arquivamento de salvamento ou cancelamento de carrinho

Confira também o autor da abertura na foto original. Com `Aplicada=false`,
o servidor impediu a execução tardia. O ERP pode preservar SP ou FN para
o histórico. Com `Aplicada=true` ou recibo confirmado, confira a ação original.

- Para salvamento, exija `Reaberto=true` para o estágio, autor e
  `VersaoAnterior` do ciclo salvo antes do F6.
- Para cancelamento, confira o autor do encerramento e a única auditoria
  `CP` do estágio, com motivo 1, autor, data e hora correspondentes. Releia
  todas as páginas duas vezes e confira cada físico da foto em CA com
  quantidade exata, sem QE restante. A auditoria CP não substitui a SE.

Se faltar uma prova, o coletor preserva a pendência e o bloqueio terminal.
Com todas as provas, grava a foto e a decisão em `archived_se_carts` no
Hive antes de retirar a tentativa de `pending_se_carts`. Mesmo que o recibo
tenha chegado antes do cancelamento, o coletor informa o cancelamento do ERP
e mantém a edição bloqueada sem reenviar o comando. Tentativas legadas sem
UUID continuam sujeitas à revisão original.

### Arquivamento de bipagem e F9

Confirme a decisão do UUID e as [provas comuns](#provas-comuns-do-cancelamento-integral).
As leituras históricas deixam de compor o saldo ativo. O
[ErpItemArchive](../../lib/data/datasources/erp_item_archive.dart) grava
o comando, o login, a decisão e a linha solicitada em `archived_se_items`.
Para uma bipagem antiga sem essa linha, exige uma única demanda do produto
com a mesma unidade. Um registro divergente para o mesmo UUID ou uma
troca de sessão impede a baixa.

Antes de retirar a pendência, o coletor salva o aviso de operação aplicada
ou impedida pelo servidor. A [exclusão individual de QE](cancelamento-carrinho.md#prova-da-exclusão-individual)
continua exigindo sua própria comprovação.
