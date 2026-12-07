# Data7 Expedição

Aplicativo Flutter para gestão de expedição e separação de pedidos, desenvolvido seguindo os princípios de **Clean Architecture** e **Domain Driven Design (DDD)**.

## 📋 Índice

- [Sobre o Projeto](#sobre-o-projeto)
- [Tecnologias](#tecnologias)
- [Arquitetura](#arquitetura)
- [Pré-requisitos](#pre-requisitos)
- [Instalação](#instalação)
- [Configuração](#configuracao)
- [Executando o Projeto](#executando-o-projeto)
- [Estrutura do Projeto](#estrutura-do-projeto)
- [Funcionalidades](#funcionalidades)
- [Testes](#testes)
- [Build e Release](#build-e-release)
- [Contribuindo](#contribuindo)

## 🎯 Sobre o Projeto

O **Data7 Expedição** é um aplicativo mobile desenvolvido em Flutter para gerenciar processos de expedição e separação de pedidos. O aplicativo oferece funcionalidades como:

- **Separação de Pedidos**: Sistema completo para separação de itens de pedidos
- **Scanner de Código de Barras**: Leitura de códigos de barras para identificação de produtos
- **Autenticação via QR Code**: Login rápido e seguro através de QR Code
- **Comunicação em Tempo Real**: Integração com Socket.IO para atualizações instantâneas
- **Sistema de Auto-Update**: Atualização automática via releases do GitHub
- **Temas Claro/Escuro**: Suporte a temas claro e escuro
- **Internacionalização**: Suporte a português (pt-BR) e inglês (en-US)

Documentação do coletor: [`docs/README.md`](./docs/README.md). Contrato Socket neste app: [`docs/socket.md`](./docs/socket.md). Fonte no servidor: `D:\Developer\Node\data7-api-pix Campo\docs` (`comunicacao.md`, `socket/protecoes-cliente.md`).

## 🛠 Tecnologias

### Principais Dependências

Restrições de dependências ficam no `pubspec.yaml`; as versões resolvidas
ficam no `pubspec.lock`. Principais:

- **Flutter SDK**: consulte [Pré-requisitos](#pre-requisitos)
- **get_it**: injeção de dependências
- **provider**: gerenciamento de estado
- **go_router**: navegação e rotas
- **dio**: cliente HTTP
- **socket_io_client**: comunicação em tempo real
- **hive**: banco de dados local
- **mobile_scanner**: scanner de código de barras
- **result_dart**: tratamento de erros

### Dependências de Desenvolvimento

- **flutter_lints**: ^6.0.0 - Linting
- **flutter_launcher_icons**: ^0.14.1 - Geração de ícones
- **hive_generator**: ^2.0.1 - Geração de adapters Hive
- **build_runner**: ^2.4.13 - Geração de código
- **mockito**: ^5.4.4 - Mocking para testes

## 🏗 Arquitetura

O projeto segue os princípios de **Clean Architecture** e **Domain Driven Design (DDD)**, organizando o código em camadas bem definidas:

```
lib/
├── domain/              # Modelos, contratos, serviços e use cases
├── data/                # Repositórios, DTOs e serviços de API/socket
├── infrastructure/      # Impressora e adapters de dispositivo
├── presentation/        # View models, controllers e coordinators
├── ui/                  # Telas e widgets
├── core/                # Tema, rotas, rede, validação e Result
├── di/                  # Locator e modules
├── l10n/                # Textos gerados
└── main.dart
```

Detalhe das pastas e da direção das dependências:
[`.cursor/rules/architecture.mdc`](./.cursor/rules/architecture.mdc).

### Princípios Aplicados

- **SOLID**: Todos os princípios SOLID são aplicados
- **Dependency Inversion**: Dependências apontam para dentro (camadas externas dependem de internas)
- **Separation of Concerns**: Cada camada tem responsabilidade única
- **Testability**: Lógica de negócio testável sem dependências externas

<a id="pre-requisitos"></a>

## 📦 Pré-requisitos

Antes de começar, certifique-se de ter instalado:

- **Flutter SDK 3.50.2 stable**, a mesma versão dos dois jobs do
  [CI](./.github/workflows/ci.yml)
- **Dart SDK 3.14.2**, incluído nesse Flutter; não instalar separadamente
- **Android Studio** ou **VS Code** com extensões Flutter
- **Git**
- **Android SDK** (para desenvolvimento Android)

Confira `flutter --version` e `flutter doctor -v` antes de validar o projeto.
O CI Android usa Java 17. Use o Gradle Wrapper versionado em `android/`,
sem depender de uma instalação global do Gradle.

O campo `environment.sdk: ^3.9.0` em `pubspec.yaml` é a restrição de Dart e
define o limite de linguagem do pacote; não significa Flutter 3.9 nem garante
que todas as dependências atuais funcionem com Dart 3.9. A política de sintaxe
continua em [coding_style.mdc](./.cursor/rules/coding_style.mdc).

## 🚀 Instalação

1. **Clone o repositório**

```bash
git clone <url-do-repositorio>
cd exp
```

2. **Instale as dependências**

```bash
flutter pub get --enforce-lockfile
```

Na instalação normal, preserve o lockfile. Para uma atualização intencional
de dependências ou do SDK, execute `flutter pub get` com o Flutter adotado,
revise o diff de `pubspec.lock` e execute a [validação](#validação-local-e-ci).
Atualize os dois jobs do CI quando mudar a versão do Flutter; não remova
`--enforce-lockfile` para esconder divergências entre SDKs.

3. **Gere os adapters do Hive** (se necessário)

```bash
dart run build_runner build --delete-conflicting-outputs
```

4. **Gere os ícones do aplicativo** (se necessário)

```bash
dart run flutter_launcher_icons
```

<a id="configuracao"></a>

## ⚙️ Configuração

### Variáveis de Ambiente

1. **Copie o arquivo de exemplo**

```bash
cp .env.exemple .env
cp integration_test/.env.exemple integration_test/.env
```

2. **Configure as variáveis no arquivo `.env`**

```env
GITHUB_OWNER=seu-usuario-github
GITHUB_REPO=nome-do-repositorio
GITHUB_TOKEN=seu-token-opcional
```

### Configuração do Android

Certifique-se de que o `AndroidManifest.xml` está configurado corretamente com as permissões necessárias:

- Internet
- Câmera (para scanner)
- Armazenamento (para downloads)

## ▶️ Executando o Projeto

### Modo Desenvolvimento

```bash
flutter run
```

### Modo Release

```bash
flutter run --release
```

### Executar em dispositivo específico

```bash
# Listar dispositivos disponíveis
flutter devices

# Executar em dispositivo específico
flutter run -d <device-id>
```

## 📁 Estrutura do Projeto

### Domain Layer

Contém a lógica de negócio pura, sem dependências de frameworks:

- **Models**: Entidades do domínio
- **Repositories**: Interfaces para acesso a dados
- **Use Cases**: Operações de negócio isoladas
- **Services**: Serviços de domínio

### Data Layer

Implementações concretas de acesso a dados:

- **Data Sources**: Fontes de dados (API, Local DB)
- **Repositories**: Implementações dos repositórios
- **DTOs**: Objetos de transferência de dados
- **Services**: Serviços de dados (API, Socket, etc.)

### Presentation

Estado e fluxo de tela:

- **ViewModels**: estado da UI
- **Controllers**: fatias extraídas do ViewModel
- **Coordinators**: orquestração entre use cases antes da navegação

### Core

Componentes compartilhados:

- **Constants**: Constantes da aplicação
- **Extensions**: Extensões de classes
- **Network**: Configuração de rede (Dio, Socket.IO)
- **Routing**: Configuração de rotas (go_router)
- **Theme**: Tema da aplicação
- **Utils**: Funções utilitárias

### UI

Interface do usuário:

- **Screens**: Telas da aplicação
- **Widgets**: Componentes reutilizáveis
- **Wrappers**: Wrappers de navegação e autenticação

## ✨ Funcionalidades

### Autenticação

- Login tradicional com usuário e senha
- Login via QR Code para acesso rápido
- Gerenciamento de sessão do usuário

### Separação de Pedidos

- Visualização de pedidos para separação
- Adição de itens ao carrinho de separação
- Cancelamento de itens
- Consulta de separações realizadas
- Próximo usuário na fila de separação

### Scanner

- Leitura de código de barras para produtos
- Configuração de scanner
- Validação de códigos

### Configurações

- Configuração de servidor API
- Configuração de scanner
- Gerenciamento de tema (claro/escuro)
- Perfil do usuário

### Auto-Update

- Verificação automática de atualizações
- Download de novas versões via GitHub
- Instalação automática de atualizações
- Feedback visual do progresso

### Comunicação em Tempo Real

- Integração com Socket.IO
- Atualizações instantâneas de pedidos
- Notificações em tempo real

## 🧪 Testes

O projeto possui testes organizados seguindo a estrutura de Clean Architecture:

```
test/
├── core/                    # Testes de componentes core
├── data/                    # Testes de repositórios
├── domain/                  # Testes de domínio
│   ├── models/            # Testes de modelos
│   └── usecases/           # Testes de casos de uso
└── mocks/                   # Mocks para testes
```

### Validação local e CI

Na raiz do repositório, com os arquivos `.env` preparados conforme
[Configuração](#configuracao), execute:

```text
flutter --version
flutter pub get --enforce-lockfile
dart run tool/verify_no_utf8_mojibake.dart
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

Essa sequência cobre as validações do job `analyze`. O job `android` instala
as mesmas dependências e executa os testes nativos. No PowerShell, a partir
da raiz:

```powershell
Push-Location android
.\gradlew.bat :app:testDebugUnitTest
Pop-Location
```

No Linux/macOS, execute `./gradlew :app:testDebugUnitTest` dentro de `android/`.
O arquivo local `android/local.properties` deve apontar `flutter.sdk` para a
instalação atual. Não use caminhos de SDKs temporários/removidos. O CI configura
esse caminho com `FLUTTER_ROOT` antes de chamar o Gradle.

`flutter test` executa a suíte de `test/`, sem backend real. Os testes de
`integration_test/` exigem dispositivo e ambiente de teste configurados e são
executados separadamente com `flutter test integration_test`.

### Validações adicionais

```bash
# Testes com cobertura
flutter test --coverage

# Teste específico
flutter test test/domain/usecases/user/register_via_qrcode_usecase_test.dart
```

## 📦 Build e Release

### Build Android (APK)

```bash
flutter build apk --release
```

### Build Android (App Bundle)

```bash
flutter build appbundle --release
```

### Script de Release

O projeto possui um script Python para facilitar o processo de release:

```text
python create-release.py
```

Antes de executá-lo, siga a [validação local](#validação-local-e-ci).
Etapas de publicação e assinatura estão no
[processo de release](./docs/release/RELEASE_PROCESS.md).

Para publicar no GitHub com APK anexado:

```text
python create-release.py --publish
```

Para exigir assinatura de producao e gerar APK + AAB:

```text
python create-release.py --publish --require-release-signing --artifact both
```

## 📚 Documentação Adicional

- [Indice da documentacao](./docs/README.md)
- [Contrato Socket.IO neste coletor](./docs/socket.md)
- [Atualizacao automatica](./docs/app-update.md)
- [Processo de Release](./docs/release/RELEASE_PROCESS.md)
- [Assinatura Android](./android/RELEASE_SIGNING_GUIDE.md)
- [Arquitetura do Projeto](./.cursor/rules/architecture.mdc)
- [Padrões de Código](./.cursor/rules/coding_conventions.mdc)
- [Guia de Testes](./.cursor/rules/testing.mdc)

## 🤝 Contribuindo

1. Faça um fork do projeto
2. Crie uma branch para sua feature (`git checkout -b feature/AmazingFeature`)
3. Commit suas mudanças (`git commit -m 'Add some AmazingFeature'`)
4. Push para a branch (`git push origin feature/AmazingFeature`)
5. Abra um Pull Request

### Padrões de Código

O projeto segue padrões rigorosos de código definidos nas regras do Cursor (`.cursor/rules/`):

- Clean Architecture + DDD
- Princípios SOLID
- Null Safety
- Convenções de nomenclatura
- Tratamento de erros com `result_dart`

## 📄 Licença

Este projeto é privado e proprietário da Data7.

## 👥 Equipe

Desenvolvido pela equipe Data7.

---

**Versão do aplicativo**: consulte `version` em [pubspec.yaml](./pubspec.yaml).

Para mais informações, consulte a documentação técnica nos arquivos `.md` na pasta `docs/`.
