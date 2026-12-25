# Salvamento ao concluir o setor

O coletor oferece o salvamento ao operador. A gravação de cada
[leitura](picking-implementation-analysis.md) ocorre separadamente.

## Quando aparece a oferta

Após uma leitura aceita, o
[PickingFlowController](../../lib/ui/widgets/card_picking/components/picking_flow_controller.dart)
executa `checkAndShowSaveCartModal`. A oferta aparece uma vez por ciclo
de conclusão, com carrinho em separação, carga concluída e sem erro.
Exige setor positivo do operador e pelo menos um item elegível. Todos os
itens do setor e sem setor devem estar concluídos segundo `isItemCompleted`.
Operador sem setor (`null` ou zero) não recebe essa oferta.

1. **Setor Concluído!** permite escolher se deseja salvar.
2. **Finalizar Separação** solicita a confirmação final. O botão fica
   desabilitado enquanto há operações de sincronização pendentes.

## Precisão das quantidades

O coletor aceita vírgula ou ponto e até quatro casas decimais na entrada.
Cada leitura convertida deve ficar entre 0,0001 e 9999,9999. A conversão
usa o fator textual completo e bloqueia resultados que exigiriam arredondamento.
O saldo considera a quantidade física, as quebras de estoque e as leituras
pendentes em unidades de 0,0001. A reversão de uma leitura usa a mesma escala.

## Confirmação e fechamento

`finishPicking` evita envios simultâneos, verifica a conexão e interrompe
o monitoramento do carrinho antes de chamar `saveCart`. A ação respeita
as [permissões de salvamento](cart-validation-service.md).

Confira no diálogo a quantidade de registros físicos e de marcas QE.
Essas contagens representam linhas, independentemente das unidades de
cada uma. Desistir encerra a ação. Para conferir a foto apresentada e
o recibo, veja o [salvamento transacional](../integracao/salvamento.md).

Após o sucesso, a tela retorna `save_cart`. O
[CartItemCard](../../lib/ui/widgets/separate_items/cart_item_card.dart)
mostra a confirmação e volta à lista de separações.

## Falha ao salvar

Se aparecer um aviso de mudança de situação, volte à lista e consulte
novamente a separação e o carrinho. Aguarde a revisão de pendências
antes de decidir por uma nova confirmação. O aviso
sozinho não identifica quem alterou o estado nem confirma o fechamento.

Se o servidor confirmou o salvamento e a releitura falhou ou divergiu,
não repita a operação. Confira o estágio, o operador de finalização e o
documento original. O coletor não presume o estado do estágio nessa situação.

| O que aparece na nova consulta | Como proceder |
| --- | --- |
| Documento ou estágio fora de **Separando** | Confira se houve fechamento ou cancelamento em outra sessão. O coletor exige que ambos estejam em **Separando** para iniciar o salvamento. |
| Documento e estágio em **Separando** | Confira as leituras, a permissão para salvar e as faltas pendentes. Resolva as pendências e verifique se a soma do físico com a falta excede o solicitado. |
| Itens finalizados com estágio aberto, ou divergência entre estágio e carrinho | Interrompa as tentativas e encaminhe para conferência no servidor. Registre empresa, separação, carrinho, percurso, item do percurso, operador, horário e mensagem exibida. |

### Confirmação pelo servidor

| Dúvida | Onde verificar |
| --- | --- |
| O servidor salvou o estágio? | [Itens enviados e recibo do carrinho](../integracao/salvamento.md) |
| A resposta se perdeu ou outro operador encerrou o carrinho? | [Resolução do UUID e autoria](../integracao/pendencias-carrinho.md#resolução-do-uuid-e-autoria) |
| O carrinho foi reutilizado ou os itens divergiram? | [Precisão e conferência do estágio](../integracao/pendencias-carrinho.md#precisão-e-conferência-do-estágio) |
| O documento também fechou? | [Recibo da finalização automática](../integracao/finalizacao-separacao.md#fechamento-após-salvar-ou-cancelar-o-último-carrinho) |

Se o resultado continuar incerto, reabra o carrinho pela lista e confira
os dados. O picking bloqueia novas leituras e salvamentos nessa tela até
a reabertura.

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
os [testes de salvamento e recuperação](../../test/domain/usecases/save_separation_cart_rollback_test.dart)
e o [roteiro de fechamento e conferência](falta-estoque-teste-manual.md#6-fechamento-e-conferência).
