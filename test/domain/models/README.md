# Testes dos modelos de domínio

Execute `flutter test test/domain/models` na raiz para validar o diretório.
Para reproduzir apenas um caso, passe o caminho do arquivo ao `flutter test`.

| Arquivo | Comportamento verificado |
| --- | --- |
| [query_builder_test.dart](query_builder_test.dart) | Filtros, operadores, valores, paginação e ordenação de consultas |
| [paged_query_test.dart](paged_query_test.dart) | Coleta de páginas e critérios de parada |
| [stock_shortage_quantity_test.dart](stock_shortage_quantity_test.dart) | Precisão e validação das quantidades de falta |
| [stock_shortage_coverage_test.dart](stock_shortage_coverage_test.dart) | Cobertura da demanda e saldo com físico e falta |

A aceitação de um operador pelo construtor de consultas não garante que o
servidor o aceite em qualquer campo. Confira as
[restrições de integração](../../../docs/socket.md) e a
[validação completa](../../../README.md#validação-local-e-ci).
Use `flutter test --coverage` para gerar um relatório da revisão atual.
