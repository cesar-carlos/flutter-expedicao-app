# Injeção de dependências

[locator.dart](locator.dart) expõe a instância compartilhada do GetIt.
`setupLocator()` registra os módulos da aplicação. Para localizar um
registro, procure o tipo contratado em [modules/](modules/).
O arquivo [index.dart](index.dart) reúne apenas parte dos tipos exportados.

| Módulo | Onde procurar |
| --- | --- |
| [Core](modules/core_module.dart) e [configuração](modules/config_module.dart) | Serviços compartilhados e preferências |
| [Socket](modules/socket_module.dart) | Conexão, emergência e eventos entre sessões |
| [Autenticação](modules/auth_module.dart) | Login e usuário |
| [Separação](modules/separation_module.dart) | Consultas de documentos, itens, percursos e estágios, salvamento do carrinho |
| [Carrinho](modules/cart_module.dart) | Inclusão, cancelamento e conferência da auditoria |
| [Picking](modules/picking_module.dart) | Leitura, falta de estoque e comandos pendentes |
| [Impressão](modules/printing_module.dart) e [atualização](modules/app_update_module.dart) | Impressoras e atualização do aplicativo |

O cancelamento combina registros de vários módulos. Por exemplo,
`CancelCartUseCase` recebe os repositórios de itens e estágios, o contexto
da falta e a verificação de pendências. As fábricas de inicialização
tardia resolvem essas dependências quando o serviço é solicitado.

Ao alterar um registro, confira os [padrões de dependências](../../.cursor/rules/dependencies_patterns.mdc)
e prefira injetar as dependências pelo construtor nos testes.
