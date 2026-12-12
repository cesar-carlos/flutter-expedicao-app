# Salvamento ao concluir o setor

O coletor oferece o salvamento ao operador. A gravação de cada
[leitura](picking-implementation-analysis.md) ocorre separadamente.

## Quando aparece a oferta

Após uma leitura aceita, o
[PickingFlowController](../../lib/ui/widgets/card_picking/components/picking_flow_controller.dart)
executa `checkAndShowSaveCartModal`. A oferta aparece uma vez por ciclo
de conclusão quando há setor definido, existe pelo menos um item do
setor ou sem setor e todos esses itens estão concluídos segundo
`isItemCompleted`. Um operador sem setor (`null`) não recebe essa oferta.

1. **Setor Concluído!** permite escolher se deseja salvar.
2. **Finalizar Separação** solicita a confirmação final. O botão fica
   desabilitado enquanto há operações de sincronização pendentes.

## Confirmação e fechamento

`finishPicking` evita envios simultâneos, verifica a conexão e interrompe
o monitoramento do carrinho antes de chamar `saveCart`. A ação respeita
as [permissões de salvamento](cart-validation-service.md).

O [SaveSeparationCartUseCase](../../lib/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart)
preserva as marcas de falta (`QE`) ao finalizar os físicos (`FN`).
O fechamento, equivalente ao F12 do desktop, verifica se o físico mais
a falta excede o solicitado. Uma operação de falta sem confirmação
bloqueia o fechamento. Um carrinho apenas com QE pode ser salvo.
O servidor decide a situação do documento e a geração de conferência.

Após o sucesso, a tela retorna `save_cart`. O
[CartItemCard](../../lib/ui/widgets/separate_items/cart_item_card.dart)
mostra a confirmação e volta à lista de separações.

## Sinais sonoros

| Evento | Método |
| --- | --- |
| Leitura parcial | `playBarcodeScan()` |
| Leitura que conclui o item | `playItemCompleted()` |
| Oferta de salvamento por setor | `playAlertComplete()` |
| Salvamento confirmado | `playSuccess()` |

Ao repetir o mesmo som no Android, o [AudioService](../../lib/core/services/audio_service.dart)
interrompe a reprodução anterior antes de tocar o arquivo novamente.

Verifique os [testes de conclusão](../../test/ui/widgets/card_picking/components/picking_flow_controller_test.dart),
os [testes de reversão do salvamento](../../test/domain/usecases/save_separation_cart_rollback_test.dart)
e o [roteiro de fechamento e conferência](falta-estoque-teste-manual.md#6-fechamento-e-conferência).
