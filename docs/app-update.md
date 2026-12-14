# Atualização do coletor pelo GitHub

O coletor consulta a versão publicada, oferece o download do APK e abre
o instalador do Android. O operador confirma a instalação.

## Ambiente

Na raiz do projeto, configure o destino das consultas no `.env`.

```env
GITHUB_OWNER=organizacao-ou-usuario
GITHUB_REPO=nome-do-repositorio
GITHUB_TOKEN=
```

**Antes de gerar o APK**, revise tanto `.env` quanto `integration_test/.env`.
O [pubspec.yaml](../pubspec.yaml) inclui ambos como recursos do aplicativo.
Mantenha os arquivos presentes e sem credenciais privadas na distribuição.
O [repositório de atualização](../lib/data/repositories/app_update_repository_impl.dart)
lê `GITHUB_TOKEN` do ambiente. Se o acesso ao release exigir autenticação,
a consulta sem credenciais pode falhar. Nesse caso, valide o canal de
distribuição antes de liberar a versão para os coletores.

## Como verificar a atualização

| Quando | Comportamento |
| --- | --- |
| [Abertura do app](../lib/main.dart) | Apenas em release, o app aguarda cerca de dois segundos e verifica se já pode consultar novamente. Sem proprietário ou repositório configurado, pula a consulta. |
| [Toque na versão no menu lateral](../lib/ui/widgets/app_drawer/app_drawer.dart) | Força a consulta mesmo dentro do intervalo de uma hora. Se faltar configuração, informa o problema ao operador. |

O [controle de atualização](../lib/presentation/viewmodels/app_update_viewmodel.dart)
evita consultas simultâneas. O intervalo de uma hora conta a partir de uma
verificação bem-sucedida, inclusive quando não há versão nova. Para investigar
uma falha de rede silenciosa na abertura, faça a verificação manual.

## Como testar uma publicação

1. Siga o [processo de release](release/RELEASE_PROCESS.md). Confira se a
   tag `vX.Y.Z+B` corresponde à versão do novo APK em `pubspec.yaml`.
2. Confirme que o release saiu do rascunho e tem um arquivo `.apk` anexado.
   Um pacote `.aab` sozinho não atende ao instalador do coletor.
3. Em um Android com uma versão anterior, toque na versão no menu lateral.
   Se não houver oferta, confira o repositório configurado e compare a
   [versão e o número do build](../lib/domain/models/app_version.dart).
4. Baixe o APK e confirme a instalação. Se o Android bloquear a abertura,
   confira a autorização para instalar apps dessa origem. A permissão
   `REQUEST_INSTALL_PACKAGES` consta no [manifesto](../android/app/src/main/AndroidManifest.xml).
5. Reabra o aplicativo e confira a versão instalada no menu lateral.
