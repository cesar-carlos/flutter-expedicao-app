# Pré-requisitos por operação

Antes de distribuir o coletor, homologue o servidor em todas as instâncias.
Confira a versão e a linhagem da base. Os marcos abaixo indicam a introdução
de cada recurso. O instalador 1.1.40 original cobre apenas parte deles.
Confira também o [formato das respostas diretas](../socket.md#canais-e-envelopes)
em consultas, gravações e erros. Uma instância que omita `Session` ou
`ResponseIn` pode provocar espera até o limite mesmo com a rede ativa.

O registro e a correção de faltas exigem debug ou
`--dart-define=FALTA_ESTOQUE_TESTE=true`. No APK padrão, a tela e a rota
ficam desabilitadas. Mesmo com F9 desligado, teste bipagem, recuperação
por UUID após reconexão, salvamento e cancelamento sem QE em duas sessões.

| Operação | O que conferir no servidor |
| --- | --- |
| [Login e perfil](login.md) | Conta global e [confirmação do perfil por empresa](login.md#escolha-da-empresa-e-primeiro-vínculo). |
| [Próxima Separação](../proxima_separacao/regras_negocio_e_implementacao.md) | Atribuição e revalidação assinadas, incluindo V000044. |
| [Iniciar e abrir](abertura.md) | `separacao.iniciar`, consulta de contexto e abertura versionada. |
| Editar | V000027 para a reabertura, [bloqueio ERP](cancelamento-erp.md), [versão de edição](reabertura.md) e [consulta de sobras F11](recuperacao-f11.md). |
| F7, F8 e lixeira | V000028 para [preservar números removidos](lotes-setor.md#recarga-das-telas-e-proteção-da-edição). |
| Bipar e recuperar SP ou F9 | V000051, `separacao.item.bipar`, os três [resolvedores](recuperacao-sp-f9.md) e `separacao.falta.cobertura`. |
| Registrar e corrigir | Eventos de falta habilitados e contrato de correção V000015 ou equivalente. Na linhagem Estacao V9 limpa, V000016 habilita o contrato sem exigir V000014 e V000015. |
| Registrar e corrigir compra (`CP`) | O servidor verifica também a V000018 e seu checksum na consulta e na gravação. Em caso de `50090` por migração ausente, inválida ou pendente, solicitar revisão do histórico da base. |
| Excluir uma QE | Atualizar o servidor antes do coletor para [consultar a prova da exclusão](cancelamento-carrinho.md#prova-da-exclusão-individual), sem migração adicional. |
| Cancelar o carrinho | [Cancelamento integral](cancelamento-carrinho.md) desde a V000019 e resolução por UUID da V000029, inclusive sem QE. |
| Salvar o carrinho | [Salvamento transacional](salvamento.md), fechamento automático da V000026 e resolução por UUID da V000029. |
| Recuperar um fechamento de carrinho | [Prova do estágio antes e depois da releitura](pendencias-carrinho.md#versão-estável-agrupamento-e-mudanças-de-qe), vínculos de QE e CO e [auditoria de cancelamento pelo ERP](cancelamento-erp.md#cancelamento-definitivo-e-pendências). |
| Imprimir o ticket | [Quantidade exata](impressao.md#quantidade-no-ticket) na consulta, inclusive para valores com 14 dígitos inteiros e quatro casas. |
