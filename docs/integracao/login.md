# Login e usuários

No servidor, consulte `expedicao-server/docs/http/login-app.md`, `expedicao-server/docs/http/qr-operador-erp.md` e
`expedicao-server/docs/http/usuario-consulta.md`. Para filtros, veja `expedicao-server/docs/contratos/consulta-http.md`.

- `Usuario` e `LoginApp` são globais. O vínculo é único por
  `CodLoginApp` e `CodUsuario`. O perfil operacional pertence ao
  `CaixaOperador` identificado por `CodEmpresa` e `CodUsuario`.
- O ERP valida a senha antes de gerar o QR. O QR contém credenciais
  reutilizáveis. Evite registrá-lo em logs e capturas.

## Leitura do QR do ERP

O [leitor](../../lib/domain/models/user/system_qrcode_data.dart) aceita um
objeto JSON direto ou em Base64 de UTF-8. Informe `CodEmpresa` e `CodUsuario`
como inteiros de 1 a 2147483647, `NomeUsuario` com 1 a 30 caracteres e
`SenhaUsuario` com 4 a 20 caracteres. Preserve maiúsculas e minúsculas.
Se o QR antigo informar `Ativo`, o valor deve ser `S`. Permissões e setores
da imagem não autorizam operações. O QR dispensa `CodLoginApp`.

No primeiro acesso sem vínculo, o servidor verifica a disponibilidade do
nome e do operador antes de criar a conta vinculada. Se já houver vínculo,
exige a senha válida da conta ativa. Se a resposta se perder, uma nova
leitura explícita do QR consulta o vínculo de novo. O coletor não tenta
cadastrar a conta por outra rota.

## Escolha da empresa e primeiro vínculo

- O login por QR envia `Nome`, `Senha`, `CodEmpresa` e `CodUsuario` para
  `POST /expedicao/login-app/qr`. O login manual usa
  `POST /expedicao/login-app`. Ambos solicitam `X-Fila: 1`. A confirmação
  do perfil vem de `GET /usuarios` com o par exato e
  prova `X-Fila-Refresh` confirmada pelo servidor com `ok`.
  A consulta global `GET /expedicao/login-app` não concede permissões.
- Ao concluir o QR, o [AuthViewModel](../../lib/presentation/viewmodels/auth_viewmodel.dart)
  confere a conta, o perfil salvo e a credencial. Se a conexão mudou
  durante o login, confirma o perfil de novo antes de abrir a sessão.
  Sair da tela, trocar de operador ou perder essa confirmação invalida
  o retorno da leitura anterior.
- No login manual vinculado, a conta global pode autenticar sem receber
  credencial quando há várias empresas. A consulta `GET /usuarios` apenas
  por `CodUsuario` identifica a empresa única ou retorna 409. Nesse caso,
  use o QR da empresa correta. Com empresa única, o coletor exige a credencial
  e a confirmação assinada do par antes de liberar a sessão operacional.
- Conta sem vínculo pode entrar na seleção sem credencial da fila.
  O cadastro comum usa `POST /expedicao/create-login-app`. Antes do primeiro
  vínculo, o coletor confirma que o perfil está ativo e disponível.
  O `PUT /expedicao/login-app?CodLoginApp=…` envia `CodEmpresa` para validar
  a empresa selecionada e `CodUsuario` para o vínculo global. Uma nova
  consulta confirma o vínculo. Sem credencial assinada, o coletor encerra
  a seleção e exige novo login antes de liberar a operação. Para trocar de empresa, saia e use o QR da outra empresa.

## Perfil confirmado e paginação

- Setor de estoque nulo, ausente ou zero permite login. A fila automática exige setor positivo.
- Cadastros duplicados na mesma empresa exigem revisão.
- O perfil por chave exige identificação, vínculo compatível e permissões
  em `S` ou `N`, inclusive a obrigação de escanear a prateleira. Os setores
  aceitam inteiros positivos, zero ou nulo. A sessão não reutiliza
  permissões de outra consulta. Veja [identidade e reconexão](sessao.md).
- A lista usa `data: []`. Envie `Offset` em múltiplos de `Limit`, pois o
  servidor ajusta o início da página. O `total` pode ficar limitado a 1500.
  A seleção conta linhas recebidas e avisa sobre itens inválidos. Uma
  página com todas as linhas inválidas gera erro.
- A consulta por chave retorna um objeto em `data` e pode omitir paginação.
  Só HTTP 404 resulta em `null`. Objeto ausente, identidade inválida ou
  código divergente geram `UserApiException` com `INVALID_RESPONSE`.

## Edição de perfil

`ProfileViewModel.saveProfile` envia a foto e, se solicitada, a nova senha.
A troca de senha exige validar a senha atual no servidor. Falha de validação
ou de rede interrompe a alteração. `copyWith(clearFotoUsuario: true)` envia
`FotoUsuario: null` para remover a foto. Omitir o campo preserva a foto.

A resposta só atualiza a sessão se ela ainda for a original e se os códigos
de login e usuário coincidirem. O primeiro vínculo tem [fluxo próprio](#escolha-da-empresa-e-primeiro-vínculo).
