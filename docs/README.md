# Documentação do coletor

## Preparar e validar

- [Ambiente de desenvolvimento](../README.md#pre-requisitos) e [validação local e CI](../README.md#validação-local-e-ci)
- [Arquitetura](../.cursor/rules/architecture.mdc), [injeção de dependências](../lib/di/README.md) e [testes dos modelos](../test/domain/models/README.md)
- [Integração HTTP e Socket.IO](socket.md) com referências ao contrato do servidor

## Operar e homologar

| Tarefa | Guia |
| --- | --- |
| Retomar trabalho ou atribuir uma separação | [Próxima Separação](proxima_separacao/regras_negocio_e_implementacao.md) |
| Conferir setor, permissões, leitura e fechamento | [Separação e picking](separacao/README.md) |
| Configurar o leitor físico | [Scanner por broadcast no Android](scanner-broadcast-android.md) |
| Registrar, corrigir ou cancelar faltas | [Roteiro manual e evidências](separacao/falta-estoque-teste-manual.md) |
| Verificar versões, autoria e resposta perdida | [Cancelamento transacional](socket.md#cancelamento-no-servidor-1140) |

## Distribuir

Consulte o [processo de release](release/RELEASE_PROCESS.md), a
[assinatura Android](../android/RELEASE_SIGNING_GUIDE.md) e a
[atualização pelo GitHub](app-update.md). As notas em `release/` registram
versões publicadas ou preparadas. Para a próxima publicação, o script
confere se existe `RELEASE_NOTES_vX.Y.Z+B.md` para a versão de
[pubspec.yaml](../pubspec.yaml).
