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
3. `addScannedItem` atualiza o físico localmente e inicia a persistência.
   O [ScanInputProcessor](../../lib/ui/widgets/card_picking/components/scan_input_processor.dart)
   redefine a quantidade temporária, invalida o cache da leitura e dispara
   a verificação de conclusão do setor.
4. Se a sincronização falhar, o coletor mostra o erro, restaura a quantidade
   afetada e recalcula o próximo item. O [salvamento do carrinho](auto-save-implementation.md)
   é uma etapa posterior.

## Saldo e avanço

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
[contrato de cancelamento](../socket.md#cancelamento-no-servidor-1140).
