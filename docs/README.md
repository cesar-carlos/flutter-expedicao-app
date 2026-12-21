# Documentação do coletor

## Preparar e validar

- [Ambiente de desenvolvimento](../README.md#pré-requisitos) e [validação local e CI](../README.md#validação-local-e-ci)
- [Arquitetura](../.cursor/rules/architecture.mdc), [injeção de dependências](../lib/di/README.md) e [testes dos modelos](../test/domain/models/README.md)
- [Integração HTTP e Socket.IO](socket.md) com referências ao contrato do servidor

## Operar e homologar

| Tarefa | Guia |
| --- | --- |
| Retomar trabalho ou atribuir uma separação | [Próxima Separação](proxima_separacao/regras_negocio_e_implementacao.md) |
| Conferir setor, permissões, leitura e fechamento | [Separação e picking](separacao/README.md) |
| Configurar o leitor físico | [Scanner por broadcast no Android](scanner-broadcast-android.md) |
| Decidir entre bipar, registrar, corrigir ou cancelar | [Regras e testes de bipagem e F9](separacao/bipagem-f9.md) |
| Investigar pendência após troca de setor ou falha de recuperação | [Procedimento para o operador e o suporte](separacao/bipagem-f9.md#pendência-sem-recuperação-automática) |
| Homologar a falta de estoque | [Roteiro manual e evidências](separacao/falta-estoque-teste-manual.md) |
| Recuperar bipagem ou F9 após queda | [Decisão por UUID e releitura](socket.md#recuperação-de-sp-e-f9) |
| Cancelar uma marca ou o carrinho inteiro | [Autoria e versões](socket.md#cancelamento-de-qe-e-do-carrinho) |

## Distribuir

**Código atual.** Confira os [pré-requisitos por operação](socket.md#pré-requisitos-por-operação).
Homologue o servidor em todas as instâncias antes dos coletores. Teste a
[bipagem](socket.md#bipagem-individual), a recuperação por UUID e o
[salvamento](socket.md#salvamento-transacional) também com o F9 desabilitado.

**Referência histórica.** Para a [versão 2.1.9+10](release/RELEASE_NOTES_v2.1.9+10.md), confirme a
compatibilidade com o servidor 1.1.40 e as migrações até V000019. Teste o
cancelamento sem faltas em duas sessões, inclusive no APK padrão.
Confira também o [conteúdo dos arquivos de ambiente](app-update.md#ambiente)
antes de gerar o APK.

Consulte o [processo de release](release/RELEASE_PROCESS.md), a
[assinatura Android](../android/RELEASE_SIGNING_GUIDE.md) e a
[atualização pelo GitHub](app-update.md). As notas em `release/` registram
versões publicadas ou preparadas. Para a próxima publicação, o script
confere se existe `RELEASE_NOTES_vX.Y.Z+B.md` para a versão de
[pubspec.yaml](../pubspec.yaml).
