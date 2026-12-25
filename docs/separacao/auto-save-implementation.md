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

No picking e na lista de carrinhos, confira no diálogo o número de
leituras físicas e de marcas de falta. São contagens de registros,
independentemente da quantidade de unidades em cada um. O coletor já
consultou todas as páginas e verificou o último uso do carrinho.
Desistir encerra a operação sem enviar o salvamento. Confirmar envia
exatamente os registros consultados, mesmo se outra sessão os alterou
enquanto o diálogo estava aberto.

O [SaveSeparationCartUseCase](../../lib/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart)
preserva as marcas de falta (`QE`) ao finalizar os físicos (`FN`).
O salvamento do carrinho verifica se o físico mais
a falta excede o solicitado. Uma operação de falta sem confirmação
bloqueia o fechamento. Um carrinho apenas com QE pode ser salvo.
O servidor decide a situação do documento e a geração de conferência.

Após o sucesso, a tela retorna `save_cart`. O
[CartItemCard](../../lib/ui/widgets/separate_items/cart_item_card.dart)
mostra a confirmação e volta à lista de separações.

## Falha ao salvar

Se aparecer um aviso de mudança de situação, volte à lista e consulte
novamente a separação e o carrinho antes de repetir a operação. O aviso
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

O coletor envia os itens ativos em uma [única operação](../integracao/salvamento.md).
O servidor finaliza os físicos, mantém as faltas e grava o cadastro do
carrinho e o estágio na mesma transação. O recibo confirma esse estágio.
O móvel relê o documento, o percurso SE e o recibo de finalização
após salvar ou cancelar o carrinho. Se o servidor fechar a separação
automaticamente, o coletor atualiza lista e detalhe sem enviar outro F12.
Consulte o [contrato de finalização](../integracao/finalizacao-separacao.md)
para conferir os estados aceitos na reconexão.

Para investigar uma tentativa sem resposta, consulte a [revisão por UUID](../integracao/pendencias-carrinho.md).
Antes do envio, o coletor persiste a pendência local por operador e servidor.
Se a sessão mudar antes da emissão, o coletor interrompe a operação, remove
a pendência sem envio e solicita nova confirmação. Se a emissão já começou,
o coletor mantém a proteção até esclarecer o resultado.
Após reiniciar ou reconectar, exige recibo V26 para o fechamento automático
e relê as separações ativas mesmo sem aviso. Se a resposta se perder,
o coletor resolve o UUID gravado antes do envio para impedir uma execução
tardia. Depois consulta o histórico, o cadastro, o progresso e os itens sem
reenviar a operação. Um fechamento feito em outra sessão do mesmo operador
não comprova que o comando local foi aplicado. Para reconhecer o
salvamento, verifica o estágio original, o autor e a finalização, compara
os itens e verifica a cronologia de uma eventual reutilização. O coletor
ignora percursos cancelados ao localizar o percurso da separação ativa.
Mesmo após sucesso, uma diferença de 0,0001 na quantidade de uma leitura
impede a baixa da pendência. O cadastro
deve corresponder ao uso atual. A recuperação só admite um novo uso
iniciado depois do encerramento original. Se o resultado
continuar incerto, reabra o carrinho pela lista e confira os dados.
Em compras com físico, a armazenagem libera os carrinhos separados do
percurso, inclusive aqueles só com QE. O estágio original permanece em
**Separado**.
O picking bloqueia novas leituras e salvamentos nessa tela até a reabertura.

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
