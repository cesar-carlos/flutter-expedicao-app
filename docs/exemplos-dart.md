# Exemplos Dart sob demanda

## Estado fechado e coleções

Consulte [sintaxe e compatibilidade](../.cursor/rules/coding_style.mdc#dart-moderno).

```dart
sealed class LoadState {
  const LoadState();
}

final class LoadIdle extends LoadState {
  const LoadIdle();
}

final class LoadReady extends LoadState {
  const LoadReady(this.count);
  final int count;
}

String label(LoadState state) => switch (state) {
  LoadIdle() => 'Aguardando',
  LoadReady(:final count) => '$count itens',
};

List<String> chips({String? badge}) => [?badge, 'separacao'];
```

## Falhas de domínio

Exemplo isolado com a [classe base do projeto](../lib/core/results/app_failure.dart).
Consulte as [regras de falhas](../.cursor/rules/domain_layer.mdc#falhas).

```dart
sealed class SaveSeparationFailure extends AppFailure {
  const SaveSeparationFailure({required super.message});
}

final class SaveSeparationEmpty extends SaveSeparationFailure {
  const SaveSeparationEmpty() : super(message: 'Separacao sem itens');
}
```
