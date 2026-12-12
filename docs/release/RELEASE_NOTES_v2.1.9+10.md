# Data7 Expedição 2.1.9 (build 10)

**Antes de atualizar os coletores**, confirme que o servidor é compatível
com a versão 1.1.40 e que a base recebeu as migrações até V000019.
O cancelamento integral exige o novo evento mesmo em carrinhos sem faltas.

## Separação e carrinhos

- O cancelamento do carrinho agora ocorre em uma única transação. Se os
  dados mudarem entre a revisão e a confirmação, o coletor atualiza a tela
  e pede nova conferência.
- Em caso de resposta perdida, o coletor mantém o aviso e consulta o
  resultado antes de permitir outra tentativa. Outras sessões recebem
  a atualização do cancelamento.
- Atualizações parciais preservam as separações que ficaram fora da página
  recebida. As consultas por setor e data seguem os filtros do servidor.

## Usuários e comunicação

- Correções na busca de usuários, remoção da foto e apresentação de falhas
  de comunicação. Respostas inválidas deixam de parecer consultas vazias.
- O limite de senha acompanha o servidor. A autenticação continua aceitando
  senhas antigas sem diferenciar maiúsculas de minúsculas.

## Falta de estoque em homologação

O APK padrão mantém o registro e a correção de faltas desativados.
O código inclui recuperação da observação, quantidades com vírgula,
cálculo do saldo descontando a falta e validação da autoria e da versão
da marca no cancelamento. Carrinhos com falta ativa exigem o recurso habilitado.

## Verificação após a atualização

1. Verificar a atualização a partir da versão 2.1.8+9 e o login por QR.
2. Conferir scanner, câmera, digitação manual e retorno do foco após modais.
3. Testar avanço e fechamento do picking em ambiente de homologação.
4. Conferir o cancelamento de um carrinho sem falta em duas sessões.
