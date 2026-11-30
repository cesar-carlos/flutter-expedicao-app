// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get back => 'Voltar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Salvar';

  @override
  String get edit => 'Editar';

  @override
  String get delete => 'Excluir';

  @override
  String get confirm => 'Confirmar';

  @override
  String get close => 'Fechar';

  @override
  String get ok => 'OK';

  @override
  String get appName => 'Data7 Expedição';

  @override
  String get appDescription => 'Sistema de expedição Data7';

  @override
  String get loginTitle => 'Faça login para continuar';

  @override
  String get username => 'Usuário';

  @override
  String get password => 'Senha';

  @override
  String get usernameHint => 'Digite seu usuário';

  @override
  String get passwordHint => 'Digite sua senha';

  @override
  String get loginButton => 'Entrar';

  @override
  String get logout => 'Sair';

  @override
  String get registerText => 'Cadastrar';

  @override
  String get registerTitle => 'Criar Nova Conta';

  @override
  String get registerSubtitle => 'Preencha os dados para criar sua conta';

  @override
  String get name => 'Nome';

  @override
  String get nameHint => 'Digite seu nome completo';

  @override
  String get confirmPassword => 'Confirmar Senha';

  @override
  String get confirmPasswordHint => 'Digite a senha novamente';

  @override
  String get profilePhoto => 'Foto do Perfil';

  @override
  String get addPhoto => 'Adicionar Foto';

  @override
  String get changePhoto => 'Alterar Foto';

  @override
  String get removePhoto => 'Remover Foto';

  @override
  String get registerButton => 'Criar Conta';

  @override
  String get backToLogin => 'Voltar ao Login';

  @override
  String get loginSystem => 'Login do Sistema';

  @override
  String get configurationNeeded => 'Configuração Necessária';

  @override
  String get configure => 'Configurar';

  @override
  String get usernameRequired => 'Por favor, digite seu usuário';

  @override
  String get passwordRequired => 'Por favor, digite sua senha';

  @override
  String passwordMinLength(int minLength) {
    return 'A senha deve ter pelo menos $minLength caracteres';
  }

  @override
  String get nameRequired => 'Por favor, digite seu nome';

  @override
  String nameMaxLength(int maxLength) {
    return 'Nome deve ter no máximo $maxLength caracteres';
  }

  @override
  String passwordMaxLength(int maxLength) {
    return 'Senha deve ter no máximo $maxLength caracteres';
  }

  @override
  String get confirmPasswordRequired => 'Por favor, confirme sua senha';

  @override
  String get passwordsDoNotMatch => 'As senhas não coincidem';

  @override
  String get emailRequired => 'Por favor, digite um email';

  @override
  String get emailInvalid => 'Por favor, digite um email válido';

  @override
  String fieldRequired(String fieldName) {
    return 'Por favor, digite $fieldName';
  }

  @override
  String fieldMustBeNumber(String fieldName) {
    return '$fieldName deve ser um número válido';
  }

  @override
  String fieldMinLength(String fieldName, int minLength) {
    return '$fieldName deve ter pelo menos $minLength caracteres';
  }

  @override
  String fieldMaxLength(String fieldName, int maxLength) {
    return '$fieldName deve ter no máximo $maxLength caracteres';
  }

  @override
  String get codeMustBeNumeric => 'Código deve ser numérico';

  @override
  String get invalidOrigin => 'Origem inválida';

  @override
  String get invalidSituation => 'Situação inválida';

  @override
  String get invalidEntityType => 'Tipo de entidade inválido (deve ser C ou F)';

  @override
  String get configTitle => 'Configurações';

  @override
  String get configSubtitle => 'Configure a URL e porta da API';

  @override
  String get serverConfigTitle => 'Configuração do Servidor';

  @override
  String get scannerConfigTitle => 'Configuração do Scanner';

  @override
  String get scannerModeLabel => 'Modo de Leitura';

  @override
  String get scannerModeFocus => 'Focus/Teclado (campo focado)';

  @override
  String get scannerModeBroadcast => 'Broadcast (intent)';

  @override
  String get broadcastActionLabel => 'Ação do Broadcast';

  @override
  String get broadcastExtraLabel => 'Chave do Extra (código de barras)';

  @override
  String get broadcastActionRequired => 'Informe a action do broadcast';

  @override
  String get broadcastExtraRequired => 'Informe a chave do extra';

  @override
  String get scannerBroadcastDefaultWarning =>
      'A action e a chave padrão funcionam com muitos coletores, mas também são previsíveis para outros apps. Quando o coletor permitir, configure valores específicos do equipamento.';

  @override
  String get scannerConfigSaved => 'Preferências do scanner salvas!';

  @override
  String get scannerConfigMenu => 'Configuração do Scanner';

  @override
  String get printerConfigTitle => 'Configuração de Impressoras';

  @override
  String get printerConfigDescription => 'Cadastre impressoras manualmente ou busque automaticamente na rede local.';

  @override
  String get printerConfigRefreshTooltip => 'Atualizar impressoras';

  @override
  String get printerConfigSearchingNetwork => 'Buscando na rede...';

  @override
  String get printerConfigSearchNetwork => 'Buscar na Rede';

  @override
  String get printerConfigAdvancedSearch => 'Busca Avancada';

  @override
  String get printerConfigAddPrinter => 'Adicionar Impressora';

  @override
  String get printerConfigEmpty => 'Nenhuma impressora cadastrada.';

  @override
  String get printerConfigDefaultBadge => 'Padrao';

  @override
  String get printerConfigTestPrinter => 'Testar impressora';

  @override
  String get printerConfigSetDefault => 'Definir como padrao';

  @override
  String get printerConfigRemoveAction => 'Remover';

  @override
  String get printerConfigRemoveTitle => 'Remover impressora';

  @override
  String printerConfigRemoveMessage(String printerName) {
    return 'Deseja remover \"$printerName\" da lista de impressoras disponiveis?';
  }

  @override
  String get printerConfigEditTitle => 'Editar impressora';

  @override
  String get printerConfigAddTitle => 'Adicionar impressora';

  @override
  String get printerConfigAddAction => 'Adicionar';

  @override
  String get printerConfigNameLabel => 'Nome';

  @override
  String get printerConfigNameHint => 'Ex: Impressora Expedicao 1';

  @override
  String get printerConfigNameRequired => 'Informe o nome da impressora';

  @override
  String get printerConfigHostLabel => 'IP/Host';

  @override
  String get printerConfigHostHint => 'Ex: 192.168.1.150';

  @override
  String get printerConfigHostRequired => 'Informe IP ou host da impressora';

  @override
  String get printerConfigPortLabel => 'Porta';

  @override
  String get printerConfigPortHint => '9100';

  @override
  String get printerConfigPortRangeRequired => 'Informe uma porta valida (1-65535)';

  @override
  String get printerConfigAdvancedTitle => 'Busca Avancada de Impressoras';

  @override
  String get printerConfigSubnetLabel => 'Prefixo de rede';

  @override
  String get printerConfigSubnetHint => 'Ex: 192.168.1';

  @override
  String get printerConfigSubnetFormatError => 'Use o formato XXX.XXX.XXX';

  @override
  String get printerConfigSubnetInvalid => 'Prefixo invalido';

  @override
  String get printerConfigStartHostLabel => 'Host inicial';

  @override
  String get printerConfigEndHostLabel => 'Host final';

  @override
  String get printerConfigHostRangeError => '1-254';

  @override
  String get printerConfigPortInvalid => 'Porta invalida';

  @override
  String get printerConfigSearchAction => 'Buscar';

  @override
  String get printerConfigHostRangeOrderError => 'Host inicial nao pode ser maior que host final.';

  @override
  String get apiUrl => 'URL da API';

  @override
  String get apiPort => 'Porta';

  @override
  String get apiUrlHint => 'Ex: 192.168.1.100';

  @override
  String get apiPortHint => 'Ex: 8080';

  @override
  String get useHttps => 'Usar HTTPS';

  @override
  String get httpsSubtitle => 'Conexão segura (SSL/TLS)';

  @override
  String get testConnection => 'Testar Conexão';

  @override
  String get previewUrl => 'Preview da URL';

  @override
  String get saveConfig => 'Salvar Configuração';

  @override
  String get lastUpdate => 'Última atualização';

  @override
  String get defaultUrl => 'localhost';

  @override
  String get defaultPort => '3001';

  @override
  String get urlRequired => 'Por favor, digite a URL da API';

  @override
  String get portRequired => 'Por favor, digite a porta';

  @override
  String get portInvalid => 'Porta deve ser um número entre 1 e 65535';

  @override
  String get registerSuccess => 'Conta criada com sucesso!';

  @override
  String get configSaved => 'Configuração salva com sucesso!';

  @override
  String get connectionSuccess => 'Conexão bem-sucedida!';

  @override
  String get profileSaved => 'Perfil atualizado com sucesso!';

  @override
  String get passwordChangedSuccess => 'Senha alterada com sucesso!';

  @override
  String get profileAndPasswordSaved => 'Perfil e senha atualizados com sucesso!';

  @override
  String get registerError => 'Erro ao criar conta';

  @override
  String get connectionError => 'Erro ao conectar com o servidor';

  @override
  String get configError => 'Erro ao salvar configuração';

  @override
  String get loginError => 'Erro ao fazer login';

  @override
  String get genericError => 'Ocorreu um erro inesperado';

  @override
  String get networkError => 'Erro de conexão de rede';

  @override
  String get timeoutError => 'Tempo limite de conexão excedido';

  @override
  String get serverNotConfigured => 'Servidor não configurado! Configure o servidor antes de fazer login.';

  @override
  String get serverNotTested => 'Servidor não testado! Teste a conexão com o servidor antes de fazer login.';

  @override
  String get loadConfigError => 'Erro ao carregar configuração';

  @override
  String get resetConfigError => 'Erro ao resetar configuração';

  @override
  String get apiUrlEmptyError => 'URL da API não pode estar vazia';

  @override
  String get portRangeError => 'Porta deve ser um número entre 1 e 65535';

  @override
  String get invalidServerResponse => 'Resposta inválida do servidor';

  @override
  String connectionFailedStatus(int statusCode) {
    return 'Falha na conexão: Status $statusCode';
  }

  @override
  String get connectionTimeout => 'Timeout de conexão';

  @override
  String get receiveTimeout => 'Timeout de resposta';

  @override
  String get connectionCheckError => 'Erro de conexão - Verifique URL e porta';

  @override
  String get badServerResponse => 'Resposta inválida do servidor';

  @override
  String get unexpectedError => 'Erro inesperado';

  @override
  String get connectionFailurePrefix => 'Erro na conexão';

  @override
  String get profileError => 'Erro ao atualizar perfil';

  @override
  String get currentPasswordRequired => 'Senha atual é obrigatória para alterar a senha';

  @override
  String get currentPasswordIncorrect => 'Senha atual incorreta';

  @override
  String get newPasswordRequired => 'Nova senha é obrigatória';

  @override
  String get passwordMinLengthProfile => 'A nova senha deve ter pelo menos 4 caracteres';

  @override
  String get confirmNewPasswordRequired => 'Confirmação da nova senha é obrigatória';

  @override
  String get passwordsDoNotMatchProfile => 'As senhas não coincidem';

  @override
  String get photoProcessingError => 'Erro ao processar a imagem';

  @override
  String get passwordChangeError => 'Erro ao alterar senha';

  @override
  String validationError(String errors) {
    return 'Dados inválidos: $errors';
  }

  @override
  String get connectionFailure => 'Falha na conexão. Verifique sua internet e tente novamente.';

  @override
  String get timeoutConnection => 'Timeout na conexão';

  @override
  String get noInternet => 'Sem conexão com a internet';

  @override
  String get serverError => 'Erro do servidor';

  @override
  String get unauthenticated => 'Usuário não autenticado';

  @override
  String get unauthorized => 'Acesso negado';

  @override
  String get invalidCredentials => 'Credenciais inválidas';

  @override
  String get dataProcessingError => 'Erro ao processar dados. Tente novamente.';

  @override
  String entityNotFound(String entity) {
    return '$entity não encontrado';
  }

  @override
  String parsingError(String details) {
    return 'Erro ao processar dados: $details';
  }

  @override
  String repositoryError(String exception) {
    return 'Erro no repositório: $exception';
  }

  @override
  String invalidState(String details) {
    return 'Estado inválido: $details';
  }

  @override
  String operationNotAllowed(String reason) {
    return 'Operação não permitida: $reason';
  }

  @override
  String get unknownError => 'Erro inesperado. Tente novamente.';

  @override
  String unknownErrorDetails(String exception) {
    return 'Erro inesperado: $exception';
  }

  @override
  String get useCaseNotAvailable => 'UseCase não disponível';

  @override
  String get httpsProtocol => 'https';

  @override
  String get httpProtocol => 'http';

  @override
  String get apiEndpoint => '/expedicao';

  @override
  String get expectedApiMessage => 'Expedição API';

  @override
  String get loading => 'Carregando...';

  @override
  String get connecting => 'Conectando...';

  @override
  String get saving => 'Salvando...';

  @override
  String get testing => 'Testando...';

  @override
  String get loadingApp => 'Carregando aplicação...';

  @override
  String get initializing => 'Inicializando...';

  @override
  String get settings => 'Configurações';

  @override
  String get refresh => 'Atualizar';

  @override
  String get retry => 'Tentar Novamente';

  @override
  String get search => 'Pesquisar';

  @override
  String get filter => 'Filtrar';

  @override
  String get clear => 'Limpar';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get connected => 'Conectado';

  @override
  String get disconnected => 'Desconectado';

  @override
  String get profileTitle => 'Meu Perfil';

  @override
  String get profileSubtitle => 'Gerencie suas informações pessoais';

  @override
  String get personalInfo => 'Informações Pessoais';

  @override
  String get changeProfilePhoto => 'Alterar Foto do Perfil';

  @override
  String get changePasswordSection => 'Alterar Senha';

  @override
  String get currentPasswordLabel => 'Senha Atual';

  @override
  String get currentPasswordHint => 'Digite sua senha atual';

  @override
  String get newPasswordLabel => 'Nova Senha';

  @override
  String get newPasswordHint => 'Digite a nova senha';

  @override
  String get confirmNewPasswordLabel => 'Confirmar Nova Senha';

  @override
  String get confirmNewPasswordHint => 'Digite a nova senha novamente';

  @override
  String get saveProfile => 'Salvar Alterações';

  @override
  String get settingsTooltip => 'Abrir configurações';

  @override
  String get backTooltip => 'Voltar';

  @override
  String get refreshTooltip => 'Atualizar dados';

  @override
  String get lastReading => 'Última leitura';

  @override
  String get lastReadingColon => 'Última leitura:';

  @override
  String get clearReading => 'Limpar Leitura';

  @override
  String get shelfCode => 'Código da Prateleira';

  @override
  String get waitProcessing => 'Aguarde, processando item...';

  @override
  String get typeBarcodeManually => 'Digite o código de barras manualmente ou toque no ícone para usar o scanner';

  @override
  String get positionProductScanner => 'Posicione o produto no scanner ou toque no ícone para usar o teclado';

  @override
  String get scannerDisabled => 'Scanner desabilitado - carrinho não está em situação de separação';

  @override
  String get cancelCart => 'Cancelar Carrinho';

  @override
  String get barcodeScannerTitle => 'Escanear Código';

  @override
  String get scannerErrorTitle => 'Erro no Scanner';

  @override
  String get scanCancelledMessage => 'Leitura cancelada.';

  @override
  String get emptyBarcodeMessage => 'Nenhum código foi lido. Tente novamente.';

  @override
  String get cameraPermissionDeniedMessage => 'Permissão de câmera negada. Libere o acesso à câmera e tente novamente.';

  @override
  String get scannerOpenErrorMessage => 'Erro ao abrir o scanner. Tente novamente.';

  @override
  String get unknownScannerError => 'Erro desconhecido';

  @override
  String scannerErrorCode(String errorCode) {
    return 'Erro: $errorCode';
  }

  @override
  String cameraInitializationError(String details) {
    return 'Erro ao inicializar câmera: $details';
  }

  @override
  String get appUpdateTitle => 'Atualização Disponível';

  @override
  String get appUpdateMessage => 'Uma nova versão do app está disponível:';

  @override
  String get appUpdateVersionLabel => 'Versão:';

  @override
  String get appUpdateLaterButton => 'Depois';

  @override
  String get appUpdateNowButton => 'Atualizar Agora';

  @override
  String get appUpdateDownloadingTitle => 'Baixando Atualização';

  @override
  String get appUpdateInstalling => 'Instalando atualização...';

  @override
  String get appUpdateCancelButton => 'Cancelar';

  @override
  String get appUpdateChecking => 'Verificando...';

  @override
  String get appUpdateNoUpdateAvailable => 'Você está usando a versão mais recente';

  @override
  String get appUpdateCheckError => 'Erro ao verificar atualização';

  @override
  String get appUpdateNotConfigured => 'GITHUB_OWNER ou GITHUB_REPO não configurados';

  @override
  String get appUpdateNetworkError => 'Sem conexão com a internet';

  @override
  String get appUpdateDownloadError => 'Erro ao baixar atualização';

  @override
  String get appUpdateInstallError => 'Erro ao instalar atualização';
}

/// The translations for Portuguese, as used in Brazil (`pt_BR`).
class AppLocalizationsPtBr extends AppLocalizationsPt {
  AppLocalizationsPtBr() : super('pt_BR');

  @override
  String get back => 'Voltar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Salvar';

  @override
  String get edit => 'Editar';

  @override
  String get delete => 'Excluir';

  @override
  String get confirm => 'Confirmar';

  @override
  String get close => 'Fechar';

  @override
  String get ok => 'OK';

  @override
  String get appName => 'Data7 Expedição';

  @override
  String get appDescription => 'Sistema de expedição Data7';

  @override
  String get loginTitle => 'Faça login para continuar';

  @override
  String get username => 'Usuário';

  @override
  String get password => 'Senha';

  @override
  String get usernameHint => 'Digite seu usuário';

  @override
  String get passwordHint => 'Digite sua senha';

  @override
  String get loginButton => 'Entrar';

  @override
  String get logout => 'Sair';

  @override
  String get registerText => 'Cadastrar';

  @override
  String get registerTitle => 'Criar Nova Conta';

  @override
  String get registerSubtitle => 'Preencha os dados para criar sua conta';

  @override
  String get name => 'Nome';

  @override
  String get nameHint => 'Digite seu nome completo';

  @override
  String get confirmPassword => 'Confirmar Senha';

  @override
  String get confirmPasswordHint => 'Digite a senha novamente';

  @override
  String get profilePhoto => 'Foto do Perfil';

  @override
  String get addPhoto => 'Adicionar Foto';

  @override
  String get changePhoto => 'Alterar Foto';

  @override
  String get removePhoto => 'Remover Foto';

  @override
  String get registerButton => 'Criar Conta';

  @override
  String get backToLogin => 'Voltar ao Login';

  @override
  String get loginSystem => 'Login do Sistema';

  @override
  String get configurationNeeded => 'Configuração Necessária';

  @override
  String get configure => 'Configurar';

  @override
  String get usernameRequired => 'Por favor, digite seu usuário';

  @override
  String get passwordRequired => 'Por favor, digite sua senha';

  @override
  String passwordMinLength(int minLength) {
    return 'A senha deve ter pelo menos $minLength caracteres';
  }

  @override
  String get nameRequired => 'Por favor, digite seu nome';

  @override
  String nameMaxLength(int maxLength) {
    return 'Nome deve ter no máximo $maxLength caracteres';
  }

  @override
  String passwordMaxLength(int maxLength) {
    return 'Senha deve ter no máximo $maxLength caracteres';
  }

  @override
  String get confirmPasswordRequired => 'Por favor, confirme sua senha';

  @override
  String get passwordsDoNotMatch => 'As senhas não coincidem';

  @override
  String get emailRequired => 'Por favor, digite um email';

  @override
  String get emailInvalid => 'Por favor, digite um email válido';

  @override
  String fieldRequired(String fieldName) {
    return 'Por favor, digite $fieldName';
  }

  @override
  String fieldMustBeNumber(String fieldName) {
    return '$fieldName deve ser um número válido';
  }

  @override
  String fieldMinLength(String fieldName, int minLength) {
    return '$fieldName deve ter pelo menos $minLength caracteres';
  }

  @override
  String fieldMaxLength(String fieldName, int maxLength) {
    return '$fieldName deve ter no máximo $maxLength caracteres';
  }

  @override
  String get codeMustBeNumeric => 'Código deve ser numérico';

  @override
  String get invalidOrigin => 'Origem inválida';

  @override
  String get invalidSituation => 'Situação inválida';

  @override
  String get invalidEntityType => 'Tipo de entidade inválido (deve ser C ou F)';

  @override
  String get configTitle => 'Configurações';

  @override
  String get configSubtitle => 'Configure a URL e porta da API';

  @override
  String get serverConfigTitle => 'Configuração do Servidor';

  @override
  String get scannerConfigTitle => 'Configuração do Scanner';

  @override
  String get scannerModeLabel => 'Modo de Leitura';

  @override
  String get scannerModeFocus => 'Focus/Teclado (campo focado)';

  @override
  String get scannerModeBroadcast => 'Broadcast (intent)';

  @override
  String get broadcastActionLabel => 'Ação do Broadcast';

  @override
  String get broadcastExtraLabel => 'Chave do Extra (código de barras)';

  @override
  String get broadcastActionRequired => 'Informe a action do broadcast';

  @override
  String get broadcastExtraRequired => 'Informe a chave do extra';

  @override
  String get scannerBroadcastDefaultWarning =>
      'A action e a chave padrão funcionam com muitos coletores, mas também são previsíveis para outros apps. Quando o coletor permitir, configure valores específicos do equipamento.';

  @override
  String get scannerConfigSaved => 'Preferências do scanner salvas!';

  @override
  String get scannerConfigMenu => 'Configuração do Scanner';

  @override
  String get printerConfigTitle => 'Configuração de Impressoras';

  @override
  String get printerConfigDescription => 'Cadastre impressoras manualmente ou busque automaticamente na rede local.';

  @override
  String get printerConfigRefreshTooltip => 'Atualizar impressoras';

  @override
  String get printerConfigSearchingNetwork => 'Buscando na rede...';

  @override
  String get printerConfigSearchNetwork => 'Buscar na Rede';

  @override
  String get printerConfigAdvancedSearch => 'Busca Avancada';

  @override
  String get printerConfigAddPrinter => 'Adicionar Impressora';

  @override
  String get printerConfigEmpty => 'Nenhuma impressora cadastrada.';

  @override
  String get printerConfigDefaultBadge => 'Padrao';

  @override
  String get printerConfigTestPrinter => 'Testar impressora';

  @override
  String get printerConfigSetDefault => 'Definir como padrao';

  @override
  String get printerConfigRemoveAction => 'Remover';

  @override
  String get printerConfigRemoveTitle => 'Remover impressora';

  @override
  String printerConfigRemoveMessage(String printerName) {
    return 'Deseja remover \"$printerName\" da lista de impressoras disponiveis?';
  }

  @override
  String get printerConfigEditTitle => 'Editar impressora';

  @override
  String get printerConfigAddTitle => 'Adicionar impressora';

  @override
  String get printerConfigAddAction => 'Adicionar';

  @override
  String get printerConfigNameLabel => 'Nome';

  @override
  String get printerConfigNameHint => 'Ex: Impressora Expedicao 1';

  @override
  String get printerConfigNameRequired => 'Informe o nome da impressora';

  @override
  String get printerConfigHostLabel => 'IP/Host';

  @override
  String get printerConfigHostHint => 'Ex: 192.168.1.150';

  @override
  String get printerConfigHostRequired => 'Informe IP ou host da impressora';

  @override
  String get printerConfigPortLabel => 'Porta';

  @override
  String get printerConfigPortHint => '9100';

  @override
  String get printerConfigPortRangeRequired => 'Informe uma porta valida (1-65535)';

  @override
  String get printerConfigAdvancedTitle => 'Busca Avancada de Impressoras';

  @override
  String get printerConfigSubnetLabel => 'Prefixo de rede';

  @override
  String get printerConfigSubnetHint => 'Ex: 192.168.1';

  @override
  String get printerConfigSubnetFormatError => 'Use o formato XXX.XXX.XXX';

  @override
  String get printerConfigSubnetInvalid => 'Prefixo invalido';

  @override
  String get printerConfigStartHostLabel => 'Host inicial';

  @override
  String get printerConfigEndHostLabel => 'Host final';

  @override
  String get printerConfigHostRangeError => '1-254';

  @override
  String get printerConfigPortInvalid => 'Porta invalida';

  @override
  String get printerConfigSearchAction => 'Buscar';

  @override
  String get printerConfigHostRangeOrderError => 'Host inicial nao pode ser maior que host final.';

  @override
  String get apiUrl => 'URL da API';

  @override
  String get apiPort => 'Porta';

  @override
  String get apiUrlHint => 'Ex: 192.168.1.100';

  @override
  String get apiPortHint => 'Ex: 8080';

  @override
  String get useHttps => 'Usar HTTPS';

  @override
  String get httpsSubtitle => 'Conexão segura (SSL/TLS)';

  @override
  String get testConnection => 'Testar Conexão';

  @override
  String get previewUrl => 'Preview da URL';

  @override
  String get saveConfig => 'Salvar Configuração';

  @override
  String get lastUpdate => 'Última atualização';

  @override
  String get defaultUrl => 'localhost';

  @override
  String get defaultPort => '3001';

  @override
  String get urlRequired => 'Por favor, digite a URL da API';

  @override
  String get portRequired => 'Por favor, digite a porta';

  @override
  String get portInvalid => 'Porta deve ser um número entre 1 e 65535';

  @override
  String get registerSuccess => 'Conta criada com sucesso!';

  @override
  String get configSaved => 'Configuração salva com sucesso!';

  @override
  String get connectionSuccess => 'Conexão bem-sucedida!';

  @override
  String get profileSaved => 'Perfil atualizado com sucesso!';

  @override
  String get passwordChangedSuccess => 'Senha alterada com sucesso!';

  @override
  String get profileAndPasswordSaved => 'Perfil e senha atualizados com sucesso!';

  @override
  String get registerError => 'Erro ao criar conta';

  @override
  String get connectionError => 'Erro ao conectar com o servidor';

  @override
  String get configError => 'Erro ao salvar configuração';

  @override
  String get loginError => 'Erro ao fazer login';

  @override
  String get genericError => 'Ocorreu um erro inesperado';

  @override
  String get networkError => 'Erro de conexão de rede';

  @override
  String get timeoutError => 'Tempo limite de conexão excedido';

  @override
  String get serverNotConfigured => 'Servidor não configurado! Configure o servidor antes de fazer login.';

  @override
  String get serverNotTested => 'Servidor não testado! Teste a conexão com o servidor antes de fazer login.';

  @override
  String get loadConfigError => 'Erro ao carregar configuração';

  @override
  String get resetConfigError => 'Erro ao resetar configuração';

  @override
  String get apiUrlEmptyError => 'URL da API não pode estar vazia';

  @override
  String get portRangeError => 'Porta deve ser um número entre 1 e 65535';

  @override
  String get invalidServerResponse => 'Resposta inválida do servidor';

  @override
  String connectionFailedStatus(int statusCode) {
    return 'Falha na conexão: Status $statusCode';
  }

  @override
  String get connectionTimeout => 'Timeout de conexão';

  @override
  String get receiveTimeout => 'Timeout de resposta';

  @override
  String get connectionCheckError => 'Erro de conexão - Verifique URL e porta';

  @override
  String get badServerResponse => 'Resposta inválida do servidor';

  @override
  String get unexpectedError => 'Erro inesperado';

  @override
  String get connectionFailurePrefix => 'Erro na conexão';

  @override
  String get profileError => 'Erro ao atualizar perfil';

  @override
  String get currentPasswordRequired => 'Senha atual é obrigatória para alterar a senha';

  @override
  String get currentPasswordIncorrect => 'Senha atual incorreta';

  @override
  String get newPasswordRequired => 'Nova senha é obrigatória';

  @override
  String get passwordMinLengthProfile => 'A nova senha deve ter pelo menos 4 caracteres';

  @override
  String get confirmNewPasswordRequired => 'Confirmação da nova senha é obrigatória';

  @override
  String get passwordsDoNotMatchProfile => 'As senhas não coincidem';

  @override
  String get photoProcessingError => 'Erro ao processar a imagem';

  @override
  String get passwordChangeError => 'Erro ao alterar senha';

  @override
  String validationError(String errors) {
    return 'Dados inválidos: $errors';
  }

  @override
  String get connectionFailure => 'Falha na conexão. Verifique sua internet e tente novamente.';

  @override
  String get timeoutConnection => 'Timeout na conexão';

  @override
  String get noInternet => 'Sem conexão com a internet';

  @override
  String get serverError => 'Erro do servidor';

  @override
  String get unauthenticated => 'Usuário não autenticado';

  @override
  String get unauthorized => 'Acesso negado';

  @override
  String get invalidCredentials => 'Credenciais inválidas';

  @override
  String get dataProcessingError => 'Erro ao processar dados. Tente novamente.';

  @override
  String entityNotFound(String entity) {
    return '$entity não encontrado';
  }

  @override
  String parsingError(String details) {
    return 'Erro ao processar dados: $details';
  }

  @override
  String repositoryError(String exception) {
    return 'Erro no repositório: $exception';
  }

  @override
  String invalidState(String details) {
    return 'Estado inválido: $details';
  }

  @override
  String operationNotAllowed(String reason) {
    return 'Operação não permitida: $reason';
  }

  @override
  String get unknownError => 'Erro inesperado. Tente novamente.';

  @override
  String unknownErrorDetails(String exception) {
    return 'Erro inesperado: $exception';
  }

  @override
  String get useCaseNotAvailable => 'UseCase não disponível';

  @override
  String get httpsProtocol => 'https';

  @override
  String get httpProtocol => 'http';

  @override
  String get apiEndpoint => '/expedicao';

  @override
  String get expectedApiMessage => 'Expedição API';

  @override
  String get loading => 'Carregando...';

  @override
  String get connecting => 'Conectando...';

  @override
  String get saving => 'Salvando...';

  @override
  String get testing => 'Testando...';

  @override
  String get loadingApp => 'Carregando aplicação...';

  @override
  String get initializing => 'Inicializando...';

  @override
  String get settings => 'Configurações';

  @override
  String get refresh => 'Atualizar';

  @override
  String get retry => 'Tentar Novamente';

  @override
  String get search => 'Pesquisar';

  @override
  String get filter => 'Filtrar';

  @override
  String get clear => 'Limpar';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get connected => 'Conectado';

  @override
  String get disconnected => 'Desconectado';

  @override
  String get profileTitle => 'Meu Perfil';

  @override
  String get profileSubtitle => 'Gerencie suas informações pessoais';

  @override
  String get personalInfo => 'Informações Pessoais';

  @override
  String get changeProfilePhoto => 'Alterar Foto do Perfil';

  @override
  String get changePasswordSection => 'Alterar Senha';

  @override
  String get currentPasswordLabel => 'Senha Atual';

  @override
  String get currentPasswordHint => 'Digite sua senha atual';

  @override
  String get newPasswordLabel => 'Nova Senha';

  @override
  String get newPasswordHint => 'Digite a nova senha';

  @override
  String get confirmNewPasswordLabel => 'Confirmar Nova Senha';

  @override
  String get confirmNewPasswordHint => 'Digite a nova senha novamente';

  @override
  String get saveProfile => 'Salvar Alterações';

  @override
  String get settingsTooltip => 'Abrir configurações';

  @override
  String get backTooltip => 'Voltar';

  @override
  String get refreshTooltip => 'Atualizar dados';

  @override
  String get lastReading => 'Última leitura';

  @override
  String get lastReadingColon => 'Última leitura:';

  @override
  String get clearReading => 'Limpar Leitura';

  @override
  String get shelfCode => 'Código da Prateleira';

  @override
  String get waitProcessing => 'Aguarde, processando item...';

  @override
  String get typeBarcodeManually => 'Digite o código de barras manualmente ou toque no ícone para usar o scanner';

  @override
  String get positionProductScanner => 'Posicione o produto no scanner ou toque no ícone para usar o teclado';

  @override
  String get scannerDisabled => 'Scanner desabilitado - carrinho não está em situação de separação';

  @override
  String get cancelCart => 'Cancelar Carrinho';

  @override
  String get barcodeScannerTitle => 'Escanear Código';

  @override
  String get scannerErrorTitle => 'Erro no Scanner';

  @override
  String get scanCancelledMessage => 'Leitura cancelada.';

  @override
  String get emptyBarcodeMessage => 'Nenhum código foi lido. Tente novamente.';

  @override
  String get cameraPermissionDeniedMessage => 'Permissão de câmera negada. Libere o acesso à câmera e tente novamente.';

  @override
  String get scannerOpenErrorMessage => 'Erro ao abrir o scanner. Tente novamente.';

  @override
  String get unknownScannerError => 'Erro desconhecido';

  @override
  String scannerErrorCode(String errorCode) {
    return 'Erro: $errorCode';
  }

  @override
  String cameraInitializationError(String details) {
    return 'Erro ao inicializar câmera: $details';
  }

  @override
  String get appUpdateTitle => 'Atualização Disponível';

  @override
  String get appUpdateMessage => 'Uma nova versão do app está disponível:';

  @override
  String get appUpdateVersionLabel => 'Versão:';

  @override
  String get appUpdateLaterButton => 'Depois';

  @override
  String get appUpdateNowButton => 'Atualizar Agora';

  @override
  String get appUpdateDownloadingTitle => 'Baixando Atualização';

  @override
  String get appUpdateInstalling => 'Instalando atualização...';

  @override
  String get appUpdateCancelButton => 'Cancelar';

  @override
  String get appUpdateChecking => 'Verificando...';

  @override
  String get appUpdateNoUpdateAvailable => 'Você está usando a versão mais recente';

  @override
  String get appUpdateCheckError => 'Erro ao verificar atualização';

  @override
  String get appUpdateNotConfigured => 'GITHUB_OWNER ou GITHUB_REPO não configurados';

  @override
  String get appUpdateNetworkError => 'Sem conexão com a internet';

  @override
  String get appUpdateDownloadError => 'Erro ao baixar atualização';

  @override
  String get appUpdateInstallError => 'Erro ao instalar atualização';
}
