# Separação e picking

Cada linha liga um comportamento ao guia, à implementação e a uma regressão.
Para o login ou a troca de operador use o [índice de acesso](../README.md#acesso-e-sessão).

## Acesso e bloqueios

| Ajuste | Guia | Código | Teste focado |
| --- | --- | --- | --- |
| Lista e filtros por empresa | [Consultas e avisos parciais](../integracao/consultas.md) | [Lista](../../lib/presentation/viewmodels/separation_viewmodel.dart) · [Eventos](../../lib/presentation/viewmodels/controllers/separation_event_coordinator.dart) | [Lista](../../test/domain/viewmodels/separation_viewmodel_test.dart) |
| Abertura manual e conclusão do setor | [Vínculo](../proxima_separacao/regras_negocio_e_implementacao.md#abertura-manual-e-inclusão-de-carrinho) | [Conclusão](../../lib/domain/usecases/check_separation_user_sector_completion/) | [Setor](../../test/domain/usecases/check_separation_user_sector_completion/) |
| Iniciar documento e abrir carrinho | [Comandos distintos](../integracao/abertura.md) | [Início](../../lib/data/repositories/start_separation_repository.dart) · [Inclusão](../../lib/domain/usecases/add_cart/add_cart_usecase.dart) | [Início](../../test/domain/usecases/start_separation/) · [Abertura](../../test/domain/usecases/add_cart/) |
| Carrinho de outro usuário | [Permissões e autoria](cart-validation-service.md) | [Validação](../../lib/domain/services/cart_validation_service.dart) | [Acesso](../../test/domain/services/cart_validation_service_test.dart) |
| Cancelamento ERP, expiração de 10 s e reconexão | [Reserva e cancelamento definitivo](../integracao/cancelamento-erp.md) | [Reserva](../../lib/domain/services/separation_cancellation_lock.dart) · [Emissão](../../lib/domain/services/active_separations.dart) | [Bloqueios](../../test/data/services/separation_cancellation_lock_test.dart) |
| F11 no desktop | [Sobras e liberação](../integracao/recuperacao-f11.md) | [Consulta](../../lib/data/repositories/recovery_blocks_query.dart) · [Regras](../../lib/domain/services/recovery_blocks.dart) | [Ações](../../test/ui/widgets/separation_access_test.dart) |

## Coleta e falta de estoque

| Ajuste | Guia | Código | Teste focado |
| --- | --- | --- | --- |
| Ordem, setor zero e próximo produto | [Ordenação](product-ordering-logic.md) | [Carga](../../lib/presentation/viewmodels/controllers/picking_item_loader.dart) | [Setor](../../test/presentation/viewmodels/controllers/picking_item_loader_test.dart) |
| Bipagem, foco e retomada do scanner | [Leitura](picking-implementation-analysis.md) | [Entrada](../../lib/ui/widgets/card_picking/picking_card_scan.dart) · [Scanner](../../lib/ui/widgets/card_picking/components/picking_scanner_policy.dart) | [Política do scanner](../../test/ui/widgets/card_picking/components/picking_scanner_policy_test.dart) |
| Gravar SP e reler saldo | [Bipagem](../integracao/bipagem.md) | [Inclusão](../../lib/domain/usecases/add_item_separation/add_item_separation_usecase.dart) | [Saldo](../../test/domain/usecases/add_item_separation_usecase_test.dart) |
| F7 e F8 no desktop | [Recarga e edição](../integracao/lotes-setor.md) | [Eventos](../../lib/data/services/cart_cancellation_events.dart) | [Avisos](../../test/data/services/cart_cancellation_events_test.dart) |
| F9, registro e correção | [Decisão](bipagem-f9.md) · [Contrato](../integracao/falta-estoque.md) | [Caso de uso](../../lib/domain/usecases/stock_shortage/stock_shortage_use_case.dart) · [Tela](../../lib/ui/screens/stock_shortage_screen.dart) | [Regra](../../test/domain/usecases/stock_shortage/) · [Tela](../../test/ui/screens/stock_shortage_screen_test.dart) |
| Precisão e cobertura QE | [Saldo](picking-implementation-analysis.md#saldo-e-avanço) | [Quantidade](../../lib/domain/models/stock_shortage_quantity.dart) · [Cobertura](../../lib/domain/models/stock_shortage_coverage.dart) | [Decimais](../../test/domain/models/stock_shortage_quantity_test.dart) · [QE](../../test/domain/models/stock_shortage_coverage_test.dart) |
| Resposta perdida, UUID e avisos de SP e F9 | [SP](../integracao/bipagem.md#recuperação-de-sp-e-f9) · [F9](../integracao/falta-estoque.md#gravação-sem-resposta) | [SP](../../lib/data/datasources/pending_scans.dart) · [F9](../../lib/data/datasources/stock_shortage_pending_store.dart) · [Avisos](../../lib/data/datasources/recovery_inbox.dart) | [SP](../../test/data/datasources/pending_scans_test.dart) · [F9](../../test/data/datasources/stock_shortage_pending_store_test.dart) · [Avisos](../../test/data/datasources/recovery_inbox_test.dart) |
| Lixeira individual de SP ou QE | [SP](../integracao/bipagem.md#exclusão-física-e-saldo) · [QE](../integracao/cancelamento-carrinho.md) | [Exclusão](../../lib/domain/usecases/delete_item_separation/) | [Exclusão](../../test/domain/usecases/delete_item_separation/) |

## Fechamento e recuperação

| Ajuste | Guia | Código | Teste focado |
| --- | --- | --- | --- |
| Oferta de salvamento e diálogos | [Fluxo de tela](auto-save-implementation.md) | [Controle](../../lib/ui/widgets/card_picking/components/picking_flow_controller.dart) | [Navegação e scanner](../../test/ui/widgets/separation_dialog_navigation_test.dart) |
| Salvar o carrinho | [Contrato](../integracao/salvamento.md) · [Falha](auto-save-implementation.md#falha-ao-salvar) | [Salvamento](../../lib/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart) | [Salvamento](../../test/domain/usecases/save_separation_cart_rollback_test.dart) |
| Cancelar o carrinho | [Cancelamento integral](../integracao/cancelamento-carrinho.md) | [Cancelamento](../../lib/domain/usecases/cancel_cart/cancel_cart_usecase.dart) | [Autoria e foto](../../test/domain/usecases/cancel_cart/) |
| F6 no desktop e edição | [Reabertura](../integracao/reabertura.md) | [Edição](../../lib/domain/services/cart_edit_guard.dart) | [Avisos](../../test/data/services/cart_cancellation_events_test.dart) |
| Salvar ou cancelar carrinho sem resposta, UUID e agrupamento CO | [Pendências](../integracao/pendencias-carrinho.md) | [Persistência](../../lib/data/datasources/pending_cart_store.dart) · [Revisão](../../lib/data/services/pending_cart_review.dart) | [Recuperação](../../test/data/datasources/pending_cart_store_test.dart) |
| F12 do documento SE e fechamento automático | [Recibo e percurso](../integracao/finalizacao-separacao.md) | [Finalização](../../lib/domain/usecases/save_separation/save_separation_usecase.dart) · [Avisos](../../lib/data/services/document_finalization_events.dart) | [F12](../../test/domain/usecases/save_separation_usecase_test.dart) |
| F10, cancelamento e F12 de conferência no desktop | [Conferência](../integracao/conferencia.md) | [Proteções](../../lib/data/repositories/conference_finalization_guard.dart) · [Avisos](../../lib/data/services/document_finalization_events.dart) | [Fechamento](../../test/data/repositories/document_finalization_guard_test.dart) · [Eventos](../../test/data/services/cart_cancellation_events_test.dart) |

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
