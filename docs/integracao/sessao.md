# Sessão, reconexão e credencial da fila

O [contrato de login](login.md) mantém uma conta
global com perfil de operação por empresa e usuário. A lista de separações
filtra a empresa confirmada na consulta, na paginação e nos avisos. O
login por senha com várias empresas exige o QR da empresa desejada.
Cadastros duplicados na mesma empresa exigem revisão.

## Entrada e troca de operador

Ao iniciar outro login, o coletor descarta imediatamente a credencial
anterior, mesmo se a nova senha for rejeitada. A atualização de perfil
envia apenas foto e eventual senha. O primeiro vínculo envia
o usuário e a empresa selecionada. Alterações concorrentes do cadastro
exigem releitura. A confirmação do perfil atual é obrigatória para liberar
as operações, mesmo com dados em disco.

Ao mudar endereço, porta ou protocolo, ou restaurar a configuração do servidor,
o coletor encerra a sessão e invalida os dados de usuário em cache. Faça novo
login no servidor de destino. Respostas anteriores do perfil, seleção de
operador e leitura do cadastro não podem restaurar a sessão antiga.

O coletor grava os dados do operador com a sessão inicialmente inativa.
Só confirma a sessão após a gravação do usuário e do indicador de login.
Se uma etapa falhar, descarta os dados parciais e cancela a credencial em
autenticação. Isso vale também para falha de confirmação do QR.

## Reconexão e restauração

A queda de conexão suspende a edição. Uma operação iniciada antes da
queda continua inválida após reconectar. O coletor relê o perfil do
operador por empresa e usuário, sem cache. Com credencial em memória,
a consulta exige confirmação de prova assinada. Sem a credencial, a
restauração e a reconexão também exigem consulta exata e a fila permanece
desabilitada. A recuperação de pendências por UUID continua disponível.
Restaurar uma sessão em disco só inicia essa recuperação após validar
o perfil. Falha de confirmação ou vínculo divergente encerra a sessão.
A reconexão não solicita nova atribuição.

Para a assinatura de uma atribuição e a retomada do documento, veja
[Próxima Separação](../proxima_separacao/regras_negocio_e_implementacao.md#identidade-e-reconexão).

## Revogação com ou sem rede

O coletor registra a prova de revogação assim que recebe a credencial e
ativa a chave em memória para confirmar o perfil antes de salvar a sessão.
Se a gravação da prova falhar, o login não ativa a credencial e tenta revogá-la. A chave
permanece só em memória. Uma reconexão preserva a credencial em uso ou
em autenticação. Após reiniciar o aplicativo, a recuperação envia as
provas antigas ao servidor correspondente. Somente HTTP 204 confirma a
revogação. Uma prova recusada com HTTP 400 permanece pendente para revisão.
O servidor atualizado aceita uma repetição se a primeira resposta se perdeu.

A validação de senha no perfil não substitui a credencial. Ao sair ou
trocar de operador, o coletor remove a chave local e envia uma prova
assinada para `POST /expedicao/login-app/fila/revogar`. Sem rede, guarda
somente a prova de revogação para o mesmo servidor e tenta entregá-la
ao reconectar ou autenticar. Se as preferências falharem, a prova fica
em arquivo privado por servidor e credencial. Se também falharem o arquivo
e a rede, só a memória permite tentar novamente durante a execução.

Até a entrega ou expiração, o servidor ainda pode aceitar a credencial
anterior. A revogação não desfaz uma atribuição
já aceita. Depois de alterar a senha ou o vínculo do usuário, entre
novamente para receber outra credencial. A cada consulta o coletor confere
a geração da sessão antes de emitir e antes de navegar, inclusive quando
o operador inicial volta ao coletor depois de outra pessoa.

## Onde conferir

- [Sessão local](../../lib/data/services/user_session_service.dart) e [integridade](../../test/data/services/user_session_integrity_test.dart)
- [Acesso às operações](../../lib/domain/services/operator_access.dart) e [troca de sessão](../../lib/domain/services/session_generation.dart)
- [Credencial](../../lib/data/services/queue_operator.dart), [revogação](../../lib/data/services/queue_revocations.dart) e [testes de entrega](../../test/data/services/queue_revocations_test.dart)
