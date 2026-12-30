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
4. Em caso de [cancelamento integral pelo ERP](cancelamento-erp.md), confira
   o histórico do estágio e a auditoria SE antes de arquivar. Nos demais
   casos, compare as leituras completas do estágio antes e depois de conferir
   a [cobertura QE](#cobertura-qe). A troca de uma leitura por outra de
   mesmo valor exige nova revisão. Antes de baixar a pendência ativa,
   aguarde a atualização do documento e das grades abertas de itens, picking
   e produtos separados. Recarga adiada, substituída ou com erro mantém o bloqueio.
5. O aviso só pode ser apresentado e reconhecido após a baixa do mesmo UUID,
   inclusive se o aplicativo reiniciar entre as gravações. Permanece no Hive
   até **Entendi**, para o login, usuário e empresa originais na mesma base.
   Avisos inválidos ficam preservados para diagnóstico sem interromper a fila.

## Cobertura QE

[ScanReview](../../lib/data/repositories/scan_review.dart) confere as leituras
do estágio e consulta `separacao.falta.cobertura` para todos os carrinhos.
Envie em `Where` as cinco chaves `CodEmpresa`, `CodSepararEstoque`,
`Item` da linha solicitada, `CodUsuario` e `CodSetorEstoqueUsuario`.
Na SP use o setor **atual**. No F9 exija o setor **original**.

Exija uma única linha com exatamente `CodEmpresa`, `CodSepararEstoque`,
`Item`, `CodProduto`, `CodUnidadeMedida` e `Falta` textual com quatro casas.
A identidade e a falta devem coincidir com a demanda relida. O servidor
confere as marcas, autoria e vínculo. O coletor repete a leitura da linha
e da situação do estágio para detectar alterações concorrentes. Se a sessão,
as quantidades ou a situação mudarem, preserve a pendência.
Veja os [testes das duas operações](../../test/data/datasources/pending_scans_test.dart).

## Concorrência

O F9 exige exclusividade na linha desde o início da operação até a releitura.
Bipagens da mesma linha podem usar a fila enquanto não houver F9 em curso.
Uma ação incompatível exige nova confirmação do operador. Resolva as
pendências antes de trocar a base por trás da mesma URL.
