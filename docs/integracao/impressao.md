# Impressão do ticket de separação

A [lista](../../lib/ui/screens/separation_screen.dart) e os
[itens](../../lib/ui/screens/separation_items_screen.dart) usam a
[mesma ação de impressão](../../lib/ui/widgets/separation/print_ticket_feedback.dart).
O coordenador procura a impressora padrão e lê a sessão. Sem impressora,
devolve `PrintTicketNoPrinterConfigured` antes de solicitar os itens.

A consulta `separar.estoque.item.impresso.consulta` filtra empresa e
separação. Aplica setor somente quando positivo e percorre todas as páginas.
Sem itens, a operação falha antes do envio. Para investigar falha de impressão
após salvar, verifique o ticket separadamente do [recibo do carrinho](salvamento.md).

## Quantidade no ticket

O [modelo de impressão](../../lib/domain/models/expedition_item_print_consultation_model.dart)
prioriza `QuantidadeExata` em texto decimal. Se o campo estiver presente
com valor nulo, tipo incorreto ou precisão acima de 14 dígitos inteiros e
quatro casas, a leitura falha. Só na ausência do campo o modelo consulta
`Quantidade`. Nesse caso, rejeita valores `double` com módulo a partir
de 2³⁹, pois podem perder a quarta casa.

O [gerador ESC/POS](../../lib/infrastructure/services/esc_pos_ticket_builder_service.dart)
imprime com vírgula e sem zeros fracionários finais. Por exemplo,
`2.5000` aparece como `2,5` e `99999999999999.9998` conserva a última
casa. Confira os [testes do ticket](../../test/infrastructure/services/esc_pos_ticket_builder_service_test.dart).

## Configuração da impressora

Confira a impressora selecionada e a identificação padrão nas
[preferências](../../lib/data/datasources/printer_preferences_service.dart).
Para investigar formatação, consulte o [repositório térmico](../../lib/data/repositories/thermal_printer_repository_impl.dart).
Para conexão e envio, use o [serviço TCP](../../lib/infrastructure/services/thermal_printer_tcp_service.dart).
Os testes de [configuração](../README.md#interface-e-infraestrutura) e de
[impressão](../separacao/README.md#fechamento-e-recuperação) cobrem etapas diferentes.
