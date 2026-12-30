<a id="documentação-do-coletor"></a>

# Índice por implementação

Escolha a linha do ajuste. Abra o trecho da regra ou do guia, o ponto de
entrada no código e o teste correspondente. Para rodar um teste na raiz,
use `flutter test` com o caminho a partir de `test/`. Investigue chamadas
adjacentes apenas se o comportamento depender delas.

## Acesso e sessão

| Ajuste | Guia | Implementação | Teste focado |
| --- | --- | --- | --- |
| QR, Base64, JSON e câmera | [Dados do ERP](integracao/login.md#leitura-do-qr-do-erp) | [Leitura](../lib/ui/screens/qrcode_login_screen.dart) · [Parser](../lib/domain/models/user/system_qrcode_data.dart) | [QR](../test/domain/models/system_qrcode_data_test.dart) · [Tela](../test/ui/screens/qrcode_login_screen_test.dart) |
| Login manual e validação da senha | [Conta e empresa](integracao/login.md#escolha-da-empresa-e-primeiro-vínculo) | [Entrada](../lib/ui/screens/login_screen.dart) · [LoginUserUseCase](../lib/domain/usecases/user/login_user_usecase.dart) · [API](../lib/data/repositories/user_repository_impl.dart) | [Credenciais](../test/domain/usecases/user/login_user_usecase_test.dart) · [Sessão](../test/domain/viewmodels/auth_viewmodel_test.dart) |
| Autenticação e cadastro por QR | [Primeiro acesso](integracao/login.md#escolha-da-empresa-e-primeiro-vínculo) | [Sessão](../lib/presentation/viewmodels/auth_viewmodel.dart) · [Cadastro QR](../lib/domain/usecases/user/register_via_qrcode_usecase.dart) | [Cadastro](../test/domain/usecases/user/register_via_qrcode_usecase_test.dart) · [Reconexão durante o login](../test/domain/viewmodels/auth_viewmodel_test.dart) |
| Primeiro vínculo, empresa e CaixaOperador | [Perfil e setores](integracao/login.md#perfil-confirmado-e-paginação) | [Seleção](../lib/presentation/viewmodels/user_selection_viewmodel.dart) · [API](../lib/data/services/user_system_api_service.dart) | [Vínculo](../test/presentation/viewmodels/user_selection_integration_contract_test.dart) · [Perfil](../test/data/services/user_system_api_service_test.dart) |
| Edição de perfil, foto e senha | [Atualização da conta](integracao/login.md#edição-de-perfil) | [Tela](../lib/ui/screens/profile_screen.dart) · [ProfileViewModel](../lib/presentation/viewmodels/profile_viewmodel.dart) | [Foto e sessão](../test/presentation/viewmodels/profile_viewmodel_test.dart) |
| Troca de operador ou servidor | [Invalidação](integracao/sessao.md#entrada-e-troca-de-operador) | [Sessão local](../lib/data/services/user_session_service.dart) · [Acesso](../lib/domain/services/operator_access.dart) | [Integridade](../test/data/services/user_session_integrity_test.dart) |
| Revalidação do perfil, restauração e reconexão | [Confirmação](integracao/sessao.md#reconexão-e-restauração) | [queueConnectionChanged e checkAuthStatus](../lib/presentation/viewmodels/auth_viewmodel.dart) · [Consulta por empresa](../lib/data/services/user_system_api_service.dart) | [Sessão e respostas atrasadas](../test/domain/viewmodels/auth_viewmodel_test.dart) · [API](../test/data/services/user_system_api_service_test.dart) |
| Credencial e revogação da fila sem rede | [Revogação](integracao/sessao.md#revogação-com-ou-sem-rede) | [Credencial](../lib/data/services/queue_operator.dart) · [Entrega](../lib/data/services/queue_revocations.dart) | [Provas pendentes](../test/data/services/queue_revocations_test.dart) |

<a id="operar-e-homologar"></a>

## Separação e conferência

| Ajuste | Rota de leitura |
| --- | --- |
| Próxima Separação, lista, vínculo, abertura, permissões, ERP e F11 | [Acesso e bloqueios](separacao/README.md#acesso-e-bloqueios) |
| Picking, scanner, teclado, prateleira, diálogos, F7, F8, F9, QE e saldos | [Coleta e falta de estoque](separacao/README.md#coleta-e-falta-de-estoque) |
| Salvar, impressão, cancelar, F6, F10, F12 e pendências do carrinho | [Fechamento e recuperação](separacao/README.md#fechamento-e-recuperação) |
| Perda de resposta, reinício ou dúvida sobre qual pendência verificar | [Recuperação por operação](socket.md#como-recuperar-uma-operação) |
| Buscar por canal HTTP ou Socket.IO | [Índice de contratos](socket.md) |

## Interface e infraestrutura

| Ajuste | Referência | Implementação | Teste focado |
| --- | --- | --- | --- |
| Tema, responsividade, componentes | [Design](../.cursor/rules/ui_ux_design.mdc) · [Reuso](../.cursor/rules/shared_components.mdc) | [Tema](../lib/core/theme/) · [Widgets comuns](../lib/ui/widgets/common/) | [Controles](../test/ui/widgets/common/shared_controls_test.dart) |
| Avisos, sessão encerrada e rotas de diálogo | [Emergência](integracao/emergencia.md) | [Host](../lib/ui/widgets/common/servidor_emergencia_host.dart) · [Rotas](../lib/ui/widgets/common/dialog_routes.dart) | [Avisos](../test/ui/widgets/common/servidor_emergencia_host_test.dart) · [Navegação](../test/ui/widgets/separation_dialog_navigation_test.dart) |
| Leitor físico e modo de entrada | [Broadcast Android](scanner-broadcast-android.md) | [Leitor](../lib/core/services/barcode_scanner_service.dart) · [Modo](../lib/core/services/scanner_mode_coordinator.dart) | [Leitura](../test/core/services/barcode_scanner_service_test.dart) · [Modo](../test/core/services/scanner_mode_coordinator_test.dart) |
| Configuração do scanner, action e extraKey | [Broadcast](scanner-broadcast-android.md#configuracao-recomendada) | [Tela](../lib/ui/screens/scanner_config_screen.dart) · [Formulário](../lib/ui/widgets/config/scanner_config_form.dart) | [Aviso de configuração](../test/ui/widgets/config/scanner_config_form_test.dart) |
| Câmera de códigos de barras, retorno e cancelamento | [Leitura por câmera](scanner-broadcast-android.md#câmera-de-códigos-de-barras) | [Serviço](../lib/ui/services/camera_barcode_scan_service.dart) · [Tela](../lib/ui/screens/camera_barcode_scanner_screen.dart) | [Retorno após aviso](../test/ui/screens/camera_barcode_scanner_screen_test.dart) |
| Impressora padrão, configuração e rede TCP | [Preferências e conexão](integracao/impressao.md#configuração-da-impressora) | [Configuração](../lib/ui/widgets/config/printer_config_form.dart) · [Preferências](../lib/presentation/viewmodels/controllers/printer_preferences_controller.dart) · [TCP](../lib/infrastructure/services/thermal_printer_tcp_service.dart) | [Configuração](../test/domain/viewmodels/config_viewmodel_printer_test.dart) · [TCP](../test/infrastructure/services/thermal_printer_tcp_service_test.dart) |
| Transporte Socket.IO | [Envelopes](socket.md#canais-e-envelopes) | [SocketRequestHelper](../lib/core/network/socket_request_helper.dart) | [Requisições](../test/core/network/socket_request_helper_test.dart) · [Identificação](../test/core/network/socket_query_contract_test.dart) |
| Atualização do aplicativo | [Ambiente e versão](app-update.md) | [Repositório](../lib/data/repositories/app_update_repository_impl.dart) | [Atualização](../test/domain/usecases/check_app_update_usecase_test.dart) |

## Preparar e validar

- [Ambiente](../README.md#pré-requisitos) · [Validação local e CI](../README.md#validação-local-e-ci) · [Regras por mudança](../.cursor/rules/rules_index.mdc)
- [Exemplos de Dart sob demanda](exemplos-dart.md) · [Arquitetura](../.cursor/rules/architecture.mdc) · [Injeção de dependências](../lib/di/README.md) · [Testes de modelos](../test/domain/models/README.md)
- Para homologação do F9, escolha um [cenário manual](separacao/falta-estoque-teste-manual.md#escolha-do-cenário). Para suporte, veja [pendências bloqueadas](separacao/bipagem-f9.md#pendência-sem-recuperação-automática).

## Distribuir

Confira os [requisitos por operação](integracao/requisitos.md), o
[ambiente do APK](app-update.md#ambiente) e a [homologação em duas sessões](separacao/falta-estoque-teste-manual.md#cancelamento-integral-em-duas-sessões).
Para a versão 2.1.9+10, consulte o [histórico](release/RELEASE_NOTES_v2.1.9+10.md).

Consulte o [processo de release](release/RELEASE_PROCESS.md), a
[assinatura Android](../android/RELEASE_SIGNING_GUIDE.md) e a
[atualização pelo GitHub](app-update.md). As notas em `release/` registram
versões publicadas ou preparadas. Para a próxima publicação, o script
confere se existe `RELEASE_NOTES_vX.Y.Z+B.md` para a versão de
[pubspec.yaml](../pubspec.yaml).
