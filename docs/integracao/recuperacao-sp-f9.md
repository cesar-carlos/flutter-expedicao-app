# Recuperação de bipagem e falta por UUID

| Operação | Resolvedor | Prova específica |
| --- | --- | --- |
| Bipagem SP | `separacao.item.bipar.resolver` | [Item gerado e setor atual](bipagem.md#recuperação-de-sp-e-f9) |
| Registro F9 | `separacao.falta.registro.resolver` | [Revisão e setor original](falta-estoque.md#gravação-sem-resposta) |
| Correção F9 | `separacao.falta.correcao.resolver` | [Revisão e setor original](falta-estoque.md#gravação-sem-resposta) |

Os resolvedores e `separacao.falta.cobertura` permanecem disponíveis mesmo
com novos lançamentos F9 desativados no servidor. A [lixeira](cancelamento-carrinho.md)
e as [pendências de fechamento](pendencias-carrinho.md) têm fluxos próprios.

## Sequência de recuperação

1. Confira servidor, empresa, login, operador, documento e linha. Mudanças
   de setor invalidam verificações em curso. Reavalie as pendências compatíveis.
   Confira a versão e a soma de verificação da foto e da decisão.
   Sem login original ou com conteúdo corrompido, preserve o registro para
   [revisão assistida](../separacao/bipagem-f9.md#pendência-sem-recuperação-automática).
2. Sem recibo ou decisão íntegra, consulte o resolvedor na sessão atual.
   Use os dados originais, inclusive UUID e `SessionId` do F9. Renove
   `Session` e `ResponseIn`. Fotos legadas válidas sem versão e soma de
   verificação exigem resolução mesmo com decisão local. Nunca reenvie a escrita.
3. `Aplicada=true` confirma a tentativa histórica. `false` impede sua execução
   tardia. Uma resposta ausente ou divergente mantém a pendência. Grave a
   decisão no Hive antes de reler. Com decisão íntegra, repita apenas leituras.
4. Confira o estágio, o saldo e a cobertura das marcas QE de todos os carrinhos.
   A consulta verifica autoria e vínculo com a linha. Antes de baixar a pendência,
   aguarde a atualização do documento e das grades abertas de itens, picking
   e produtos separados. Recarga adiada, substituída ou com erro mantém o bloqueio.
5. O aviso só pode ser apresentado e reconhecido após a baixa do mesmo UUID,
   inclusive se o aplicativo reiniciar entre as gravações. Permanece no Hive
   até **Entendi**, para o login, usuário e empresa originais na mesma base.
   Avisos inválidos ficam preservados para diagnóstico sem interromper a fila.

## Concorrência

O F9 exige exclusividade na linha desde o início da operação até a releitura.
Bipagens da mesma linha podem usar a fila enquanto não houver F9 em curso.
Uma ação incompatível exige nova confirmação do operador. Resolva as
pendências antes de trocar a base por trás da mesma URL.
