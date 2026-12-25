# Ordenação e próximo item

## Filtro por setor

O [PickingItemLoader](../../lib/presentation/viewmodels/controllers/picking_item_loader.dart)
consulta os itens da empresa e da separação. Sem setor definido
(`null` ou zero), carrega todos. Com setor positivo, combina duas consultas paginadas.

- `CodSetorEstoque IN (setor do operador, 0)`
- `CodSetorEstoque IS NULL`

O servidor combina filtros com `AND`. A união ocorre no coletor, sem SQL
bruto. Cada consulta ordena por `EnderecoDescricao` e `Item`. O coletor
remove duplicatas por item e produto, incorpora as conversões de unidade
quando solicitadas e aplica os filtros locais.

## Ordem de coleta

[PickingUtils.sortItemsByAddress](../../lib/core/utils/picking_utils.dart)
prioriza itens sem setor e depois itens do setor do operador. Dentro do
grupo, endereços com prefixo numérico vêm primeiro. O número inicial é
comparado como número e o texto desempata sem distinguir maiúsculas.

Por exemplo, para o operador do setor 3, um item sem setor em `10-A`
vem antes de um item do setor 3 em `02-A`. Entre dois itens do setor 3,
`02-A` vem antes de `10-A`. Um produto exclusivo do setor 5 fica fora.

O [NextItemCacheManager](../../lib/presentation/viewmodels/controllers/next_item_cache_manager.dart)
guarda o primeiro item incompleto da lista ordenada. Quando o próximo item
não está disponível, o resolvedor pode recalculá-lo com
`PickingUtils.findNextItemToPick`. A conclusão considera o
[saldo após as faltas](picking-implementation-analysis.md#saldo-e-avanço).

Consulte os [testes de carregamento](../../test/presentation/viewmodels/controllers/picking_item_loader_test.dart)
e os [testes do picking](../../test/presentation/viewmodels/card_picking_viewmodel_test.dart).
