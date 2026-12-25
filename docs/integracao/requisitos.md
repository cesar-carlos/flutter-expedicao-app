# Pré-requisitos por operação

O acesso à tela e à rota de falta de estoque (F9) exige debug ou `--dart-define=FALTA_ESTOQUE_TESTE=true`.
Conferir também a versão instalada do servidor e a linhagem da base.
Os marcos abaixo indicam quando cada recurso entrou no contrato. Para o
código atual, verificar em todas as instâncias os canais de recuperação
da V51 e a consulta de cobertura, inclusive após uma reconexão.

| Operação | O que conferir no servidor |
| --- | --- |
| [Login e perfil](login.md) | Operador por empresa em `/usuarios`, conta global e confirmação de `X-Fila-Refresh` quando houver credencial. |
| [Próxima Separação](../proxima_separacao/regras_negocio_e_implementacao.md) | Atribuição e revalidação assinadas, incluindo V000044. |
| [Iniciar e abrir](abertura.md) | `separacao.iniciar`, consulta de contexto e abertura versionada. |
| Editar | [Bloqueio ERP](cancelamento-erp.md), [versão de edição](reabertura.md) e [consulta de sobras F11](recuperacao-f11.md). |
| Bipar e recuperar SP ou F9 | V000051, `separacao.item.bipar`, os três [resolvedores](bipagem.md#recuperação-de-sp-e-f9) e `separacao.falta.cobertura`. |
| Registrar e corrigir | Eventos de falta habilitados e contrato de correção V000015 ou equivalente. Na linhagem Estacao V9 limpa, V000016 habilita o contrato sem exigir V000014 e V000015. |
| Registrar e corrigir compra (`CP`) | O servidor verifica também a V000018 e seu checksum na consulta e na gravação. Em caso de `50090` por migração ausente, inválida ou pendente, solicitar revisão do histórico da base. |
| Cancelar o carrinho | [Cancelamento integral](cancelamento-carrinho.md) desde a V000019 e resolução por UUID da V000029, inclusive sem QE. |
| Salvar o carrinho | [Salvamento transacional](salvamento.md), fechamento automático da V000026 e resolução por UUID da V000029. |
