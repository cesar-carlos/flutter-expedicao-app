# Data7 Expedição

Coletor Flutter para separar pedidos por setor, conferir produtos com scanner
ou teclado e acompanhar o andamento dos carrinhos. A versão do aplicativo
fica em [pubspec.yaml](pubspec.yaml).

- [Índice por implementação, com código e testes](docs/README.md)
- [O que conferir se o carrinho não salvar](docs/separacao/auto-save-implementation.md#falha-ao-salvar)
- [Próxima Separação](docs/proxima_separacao/regras_negocio_e_implementacao.md) e [picking](docs/separacao/README.md)
- [Roteiro de teste de falta de estoque](docs/separacao/falta-estoque-teste-manual.md)
- [Integração HTTP e Socket.IO](docs/socket.md)

<a id="pre-requisitos"></a>

## Pré-requisitos

Use **Flutter 3.50.2 stable** com o Dart 3.14.2 incluído no SDK, Git,
Android SDK e Java 17. O projeto usa o Gradle Wrapper de `android/`.
Confira o ambiente com `flutter --version` e `flutter doctor -v`.

A restrição `environment.sdk: ^3.9.0` define o limite inferior da linguagem
Dart. Para reproduzir a resolução das dependências, use o Flutter dos dois
jobs do [CI](.github/workflows/ci.yml) e o [lockfile](pubspec.lock) versionado.

**Antes de distribuir esta revisão**, verifique os [requisitos do servidor](docs/integracao/requisitos.md)
em todas as instâncias. Mesmo sem faltas, o coletor usa a [bipagem da V51](docs/integracao/bipagem.md),
o salvamento transacional e a recuperação por UUID. O instalador 1.1.40
original cobre apenas parte desses recursos.

O registro e a correção de faltas ficam desativados no APK de release padrão.
Para homologar essas operações, use uma compilação de depuração ou siga o
[roteiro de teste](docs/separacao/falta-estoque-teste-manual.md#preparação)
com `--dart-define=FALTA_ESTOQUE_TESTE=true`.

<a id="configuracao"></a>

## Instalação e configuração

Para um novo checkout, execute no diretório onde ficará o projeto.

```text
git clone https://github.com/cesar-carlos/flutter-expedicao-app.git exp
cd exp
```

Na raiz do projeto, crie apenas os arquivos de ambiente ausentes.
Os dois arquivos são listados como recursos do app em `pubspec.yaml`.

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.exemple .env }
if (-not (Test-Path integration_test/.env)) { Copy-Item integration_test/.env.exemple integration_test/.env }
```

Consulte a [configuração da atualização via GitHub](docs/app-update.md).
Não versione os arquivos locais nem inclua credenciais privadas em APKs
distribuídos. Confira o caminho `flutter.sdk` em `android/local.properties`.

```text
flutter pub get --enforce-lockfile
flutter devices
flutter run
```

Para selecionar um dispositivo, use `flutter run -d <device-id>`.
Na configuração do coletor, selecione o servidor do ambiente autorizado.
Para homologar falta de estoque, siga a [preparação do roteiro](docs/separacao/falta-estoque-teste-manual.md#preparação).

## Validação local e CI

Execute os comandos na raiz com os arquivos de ambiente preparados.

```text
python tool/verify_docs.py
python -m unittest discover -s tool -p "test_verify_docs.py"
flutter --version
flutter pub get --enforce-lockfile
dart run tool/verify_no_utf8_mojibake.dart
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

Os dois primeiros comandos exigem Git e Python 3.9 ou superior, sem instalar
pacotes. O job `analyze` valida primeiro a [documentação e seus índices](.cursor/rules/rules_authoring.mdc#documentação-por-implementação).
Depois verifica o lockfile, a codificação, a análise estática e os testes de `test/`. O job `android` executa os testes nativos. No PowerShell,
use o wrapper a partir da pasta Android.

```powershell
Push-Location android
try { .\gradlew.bat :app:testDebugUnitTest } finally { Pop-Location }
```

Para cobertura, use `flutter test --coverage`. Os testes de integração
exigem dispositivo e ambiente de teste configurados. Execute-os à parte
com `flutter test integration_test`. A aprovação do CI deixa pendente a
homologação com o servidor e os coletores reais.

Ao atualizar dependências intencionalmente, rode `flutter pub get`, revise
o diff de `pubspec.lock` e repita a validação. Se mudar o SDK, mantenha os
dois jobs do CI alinhados. Gere adaptadores Hive ou ícones somente ao mudar
as respectivas entradas.

```text
dart run build_runner build --delete-conflicting-outputs
dart run flutter_launcher_icons
```

## Manutenção e distribuição

- [Arquitetura e camadas](.cursor/rules/architecture.mdc), [injeção de dependências](lib/di/README.md) e [regras do projeto](AGENTS.md)
- [Processo de release](docs/release/RELEASE_PROCESS.md) e [assinatura Android](android/RELEASE_SIGNING_GUIDE.md)
- Para gerar artefatos locais, use `flutter build apk --release` ou `flutter build appbundle --release`. O processo de publicação usa `python create-release.py`.

Projeto privado e proprietário da Data7.
