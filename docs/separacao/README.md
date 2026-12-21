# Separação e picking

Comece por [Próxima Separação](../proxima_separacao/regras_negocio_e_implementacao.md)
para entender a atribuição do documento e a inclusão de carrinhos.

| Etapa | Referência |
| --- | --- |
| Abrir o carrinho e conferir permissões | [Acesso, setor e autoria](cart-validation-service.md) |
| Identificar o próximo produto | [Filtros e ordenação](product-ordering-logic.md) |
| Escolher a ação ou investigar uma pendência bloqueada | [Matriz de bipagem e F9](bipagem-f9.md) |
| Ler códigos e acompanhar o saldo | [Fluxo de picking](picking-implementation-analysis.md) |
| Concluir o setor ou salvar o carrinho | [Confirmação de salvamento](auto-save-implementation.md) |
| Investigar aviso de mudança de situação ou perda de conexão ao salvar | [Falha ao salvar](auto-save-implementation.md#falha-ao-salvar) |
| Conferir uma bipagem ou falta após queda de conexão | [Decisão por UUID e releitura](../socket.md#recuperação-de-sp-e-f9) |
| Informar ou alterar uma falta | [Contrato da falta de estoque](../socket.md#falta-de-estoque-no-exp) |
| Excluir uma marca ou cancelar o carrinho | [Cancelamento e reconciliação](../socket.md#cancelamento-de-qe-e-do-carrinho) |

## Validação

O [roteiro manual](falta-estoque-teste-manual.md) separa os casos a executar
das evidências já coletadas. Para verificar o código sem backend, execute na
raiz do projeto os grupos relevantes da [suíte local](../../README.md#validação-local-e-ci).

```text
flutter test test/domain/usecases/add_item_separation_usecase_test.dart test/data/datasources/pending_scans_test.dart test/data/datasources/recovery_inbox_test.dart
flutter test test/domain/usecases/stock_shortage test/data/repositories/stock_shortage_repository_test.dart test/ui/screens/stock_shortage_screen_test.dart
flutter test test/domain/usecases/cancel_cart test/domain/viewmodels/separation_items_viewmodel_test.dart test/data/services/cart_cancellation_events_test.dart test/ui/widgets/cart_cancel_confirmation_dialog_test.dart
flutter test test/presentation/viewmodels/card_picking_viewmodel_test.dart test/domain/usecases/save_separation_cart_rollback_test.dart
```
