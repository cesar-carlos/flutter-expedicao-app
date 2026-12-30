# Da leitura à gravação no picking

## Leitura e foco

[PickingCardScan](../../lib/ui/widgets/card_picking/picking_card_scan.dart)
recebe a leitura e coordena o campo de entrada. Após confirmar, o campo
recupera o foco quando a tela está ativa e não há um diálogo em primeiro plano.
No modo scanner, o teclado permanece fechado. No modo manual, o teclado
é exibido. A tela de falta suspende a leitura e preserva a preferência ao voltar.

Consulte o [controle do teclado](../../lib/ui/widgets/card_picking/components/keyboard_toggle_controller.dart),
os [testes de foco](../../test/ui/widgets/card_picking/components/keyboard_toggle_controller_test.dart)
e a [configuração do leitor Android](../scanner-broadcast-android.md).

## Validação e sincronização

1. [CardPickingViewModel](../../lib/presentation/viewmodels/card_picking_viewmodel.dart)
   recebe o código em `processScan` e delega ao
   [PickingScanResolver](../../lib/presentation/viewmodels/controllers/picking_scan_resolver.dart).
2. A validação considera o [próximo item](product-ordering-logic.md),
   o setor, a prateleira, o código do produto, a conversão de unidade e o saldo.
   `ScanUiController` trata o resultado na tela.
3. `addScannedItem` atualiza a prévia na tela e inicia a persistência.
   O [ScanInputProcessor](../../lib/ui/widgets/card_picking/components/scan_input_processor.dart)
   redefine a quantidade temporária, invalida o cache da leitura e dispara
   a verificação de conclusão do setor.
4. O coletor processa em ordem as leituras da mesma linha. Cada bipagem
   persiste o UUID e envia uma leitura SP em `separacao.item.bipar`. Na mesma transação,
   o servidor recalcula a quantidade física. O coletor relê a linha e
   usa o saldo retornado, que pode incluir alterações de outros operadores.
   Apenas a prévia da tela inclui as leituras locais ainda na fila.
   A exclusão física também usa uma única mutação seguida de releitura.
   Consulte o [contrato de gravação](../integracao/bipagem.md).
5. Sem recibo, o coletor resolve o UUID em `separacao.item.bipar.resolver` e consulta as leituras e o saldo sem reenviar
   a operação nem tentar compensar a gravação. Em conflito `50092` ou
   resultado incerto na bipagem, desfaz a indicação
   provisória na tela, interrompe as leituras pendentes e bloqueia o
   [salvamento](auto-save-implementation.md) nessa tela. Reabra o carrinho
   e confira os itens e o total antes de ler novamente. Se divergirem,
   interrompa a coleta e solicite a conferência do documento no servidor.

## Saldo e avanço

O [seletor](../../lib/ui/widgets/card_picking/widgets/quantity_selector_card.dart)
aceita vírgula ou ponto. A [conversão da embalagem](../../lib/domain/models/separate_item_consultation_model.dart)
usa o fator textual completo. O resultado precisa ficar entre `0,0001` e
`99999999999999,9999` e caber em quatro casas sem arredondar. Por exemplo,
10 × 1,00001 resulta em 10,0001. Dividir 1 por 3 impede a gravação.

A quantidade física prevista é o total solicitado menos a falta ativa da
linha. O saldo desconta também as leituras físicas, inclusive as que ainda
estão sincronizando. O seletor define quanto será coletado **na próxima
leitura**. Uma embalagem convertida acima do saldo deve ser recusada.

| Solicitado | Falta | Físico | Saldo | Ação |
| ---: | ---: | ---: | ---: | --- |
| 10 | 0 | 5 | 5 | Continuar a coleta |
| 10 | 3 | 5 | 2 | Permitir até 2 unidades |
| 10 | 3 | 7 | 0 | Avançar ao próximo item |
| 10 | 2 | 7 | 1 | Retomar a linha após correção |

A marca de falta (`QE`) não representa uma unidade física. O servidor
valida o total na gravação. Confira os [casos de teste do saldo](../../test/domain/models/stock_shortage_coverage_test.dart)
e o [roteiro de registro antes do fim da coleta](falta-estoque-teste-manual.md#registro-antes-de-terminar-a-coleta).

## Alterações e cancelamento

O menu do picking oferece a ação de falta para o próximo item quando
o recurso está habilitado. A lista de pendentes permite selecionar uma
linha. Em **Produtos Separados**, a lixeira de uma QE cancela somente
essa falta. A lista de carrinhos oferece o cancelamento integral.
Consulte as [permissões](cart-validation-service.md) e o
[contrato de cancelamento](../integracao/cancelamento-carrinho.md).
