# Consultas e atualizações parciais

Consulte `contratos/consulta-socket.md`, `contratos/where.md`,
`contratos/paginacao.md`, `socket/listen.md` e `socket/escuta.md` no servidor.

| Escopo | Critério |
| --- | --- |
| Filtros | `QueryBuilder.buildWhereParams()` gera `Where` como lista de pares `{key, value}`. |
| Separações | `SeparationFiltersController` usa igualdade em `CodSetorEstoque`. Para `DataEmissao`, usa início do dia inclusivo e início do próximo dia exclusivo. Evite `LIKE` nesses filtros. `CodSetoresEstoque` é uma lista da resposta, sem uso como filtro. |
| Picking com setor | [Filtro e união das páginas por setor](../separacao/product-ordering-logic.md#filtro-por-setor) |
| Itens de conferência | O helper exige igualdade com `CodCarrinho` numérico positivo em `conferir.item.consulta` e `conferencia.item.consulta`. |

`allRows()` percorre páginas de 200 registros por padrão. O limite local é
de 200 páginas. Sem limite explícito, o servidor pode devolver apenas 1500
registros. Use ordenação determinística com desempate por chave. O padrão
`ORDER BY (SELECT NULL)` não garante continuidade. Mesmo com ordenação,
alterações concorrentes podem deslocar linhas entre consultas.

A lista inicial usa `separar.consulta`. O aviso `separar.consulta.listen` entrega uma página global de até 20 registros
por padrão. O servidor espera 8 s após cada ciclo, suprime conteúdo repetido
e aumenta a espera em caso de falhas. Mantenha a consulta inicial. A ausência
de uma linha nessa página não indica exclusão.

`SeparationEventCoordinator` mescla o `Data` por `(CodEmpresa, CodSepararEstoque)`.
Remove apenas linhas recebidas que deixaram de atender aos filtros,
preserva `currentPage` e `hasMoreData` e evita nova consulta por evento.
`separar.update.listen` admite esse mesmo formato ou `Mutation` com ou
sem `Session`. Os listeners gerais de CRUD e da lista usam `allEvent: true`.
O [cancelamento pelo ERP](cancelamento-erp.md) tem tratamento próprio.

## Avisos dos repositórios

O [repositório genérico](../../lib/data/repositories/event_repository/event_generic_repository_impl.dart)
combina o [prefixo registrado](../../lib/di/modules/socket_module.dart) com a ação.

- Lista de separações — `separar.insert.listen`, `separar.update.listen` e `separar.delete.listen`.
- Estágios — `carrinho.percurso.estagio.insert.listen`, `carrinho.percurso.estagio.update.listen` e `carrinho.percurso.estagio.delete.listen`.

São assinaturas do coletor. Para comandos transacionais, consulte os avisos
específicos de cada operação no [índice de canais](../socket.md).
