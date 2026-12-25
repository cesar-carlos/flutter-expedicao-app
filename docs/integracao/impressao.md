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

## Configuração da impressora

Confira a impressora selecionada e a identificação padrão nas
[preferências](../../lib/data/datasources/printer_preferences_service.dart).
Para investigar formatação, consulte o [repositório térmico](../../lib/data/repositories/thermal_printer_repository_impl.dart).
Para conexão e envio, use o [serviço TCP](../../lib/infrastructure/services/thermal_printer_tcp_service.dart).
Os testes de [configuração](../README.md#interface-e-infraestrutura) e de
[impressão](../separacao/README.md#fechamento-e-recuperação) cobrem etapas diferentes.
