# Bipagem e F9 no coletor móvel

Para decidir quanto separar, consulte a [referência de negócio do servidor](https://github.com/cesar-carlos/data7-expedicao-node/blob/main/docs/expedicao/bipagem-f9.md). Os números abaixo correspondem aos mesmos dez casos. Para verificar a instalação, consulte os [pré-requisitos por operação](../socket.md#pré-requisitos-por-operação). A disponibilidade do F9 depende da configuração do aplicativo e do servidor.

## Matriz de decisão no coletor

| Caso | O que você observa | Como proceder |
| --- | --- | --- |
| 1. Identidade e setor | O operador mudou ou a linha pertence a outro setor. | Confira empresa, login e usuário do processo. Atualize o cadastro se estiver desatualizado. Dois setores positivos diferentes impedem o lançamento. Zero ou nulo dispensa apenas essa comparação. |
| 2. Destino e bloqueios | Carrinho fechado, reserva do ERP, cancelamento ou sobra do F11. | Pare a coleta afetada. Após expiração ou liberação, aguarde a consulta do servidor. Se o documento foi cancelado, preserve as tentativas anteriores para conferência. Consulte os [bloqueios do ERP](../socket.md#cancelamento-da-separação-pelo-erp) e do [F11](../socket.md#recuperação-pelo-f11-do-desktop). |
| 3. Bipagem | Há saldo positivo para o produto no estágio aberto. | Bipe a quantidade física. Confira a linha atualizada pelo servidor. Com 10 solicitadas, 7 físicas e 2 em falta, ainda cabe 1. A marca de falta (QE) não aumenta o físico. |
| 4. Registro | Não existe falta ativa na linha solicitada. | Use **Informar falta**, confira a linha e o carrinho, digite o total positivo e o motivo. A sugestão é o saldo disponível. Confirme uma vez. |
| 5. Correção | A marca já existe e o autor pode editá-la. | Use **Alterar falta** no estágio original. Para passar de 2 para 3, informe 3. Confira a observação. Aceitam-se até quatro casas decimais. |
| 6. Exclusão | O total correto é zero. | O autor usa **Produtos Separados → Cancelar falta** e confirma a marca exata. Se a versão mudou, recarregue antes de decidir. Se perder a resposta da lixeira, consulte a marca e o saldo. O resolvedor do F9 não cobre exclusão. |
| 7. Concorrência | Outra ação ocupa a linha ou chegou uma revisão nova. | Aguarde a releitura. Revise o saldo antes de confirmar outra ação. Uma notificação não deve substituir o texto que você está editando. |
| 8. Resposta incerta | Houve desconexão, demora ou reinício depois de confirmar. | Volte à conexão e à identidade originais. Aguarde a recuperação automática. No F9, use **Verificar operação** se disponível. Não repita a bipagem ou o lançamento. |
| 9. Cobertura | O resultado foi confirmado, mas faltou atualizar o saldo, o estágio ou as marcas. | Aguarde a releitura. Se ela falhar, mantenha a pendência. A falta da linha precisa coincidir com a cobertura dos carrinhos. |
| 10. Avisos | Chegou atualização de outra estação ou aviso de recuperação. | Confira a grade e o carrinho. No aviso de recuperação, leia a separação, o item e o resultado antes de tocar em **Entendi**. A ciência não altera o estoque. |

## O que o resultado confirma

- **Aplicada** confirma a tentativa original. A leitura pode ter sido removida ou a falta alterada depois. Confira o saldo atual antes de prosseguir.
- **Não aplicada** significa que o servidor bloqueou a execução futura daquele UUID. Após a releitura, decida se ainda é necessário lançar. Uma nova confirmação cria outra operação.
- **Sem decisão** mantém o comando original. A partir da V51, o coletor usa o [resolvedor por UUID](../socket.md#recuperação-de-sp-e-f9). Os resolvedores e a consulta de cobertura continuam disponíveis mesmo com novos lançamentos F9 desativados no servidor. Depois de guardar uma decisão íntegra, o coletor repete apenas as consultas e a atualização das grades. O suporte a duplicatas no servidor não é uma instrução para reenviar.
- **Recusa explícita do envio inicial de F9** com `50090`, `50092` ou `NOT_FOUND` permite **Recarregar contexto**. Leia a causa antes de confirmar. Um `50091` pode indicar conflito de UUID. Preserve a tentativa e verifique a operação. Uma falha do resolvedor não equivale a uma recusa inicial.

## Pendência sem recuperação automática

1. **Preserve a tentativa.** Não reinstale o aplicativo, não limpe os dados do coletor, não altere o pedido salvo nem lance de novo em outro dispositivo. Confira o produto e a quantidade física no carrinho.
2. **Confira a identidade.** Use o mesmo servidor, empresa, login e operador do processo. Uma nova conexão é válida. O F9 pendente exige também o setor original. A bipagem verifica a cobertura com o setor atual. Uma troca de operador não transfere a tentativa.
3. **Se o setor mudou definitivamente**, encaminhe ao responsável pelo cadastro e ao suporte. Informe o setor anterior e o atual. Não use credenciais de terceiros nem altere o setor apenas para contornar a trava. O móvel não oferece transferência ou baixa manual dessa pendência.
4. **Se persistirem erro de integridade, conflito ou divergência de saldo**, registre horário, versão do aplicativo e servidor, empresa, documento, item solicitado, produto, unidade, quantidade, carrinho, percurso, estágio, ação e mensagem. Inclua UUID da operação e item da leitura ou marca quando disponíveis. Não envie senhas, tokens ou arquivos completos do dispositivo.
5. **Para o suporte**, confira o cadastro da empresa, a decisão histórica, o vínculo da QE com a linha, o autor do último registro, o histórico de remoções e o físico de todos os estágios válidos. Se a decisão já estiver salva, investigue a falha da consulta. Com identidade ou conteúdo incerto, mantenha o bloqueio e encaminhe para análise técnica.
6. **Retome** quando a pendência tiver sido reconciliada, a tela mostrar o saldo conferido e o servidor permitir editar o documento e o estágio. Se o documento já fechou, consulte o histórico e não retome a coleta.

## Testes por decisão

| Casos | Regressões do coletor |
| --- | --- |
| 1 e 2 | [Troca de login e setor no F9](../../test/ui/screens/stock_shortage_screen_test.dart) e [reconexão, reserva e documento cancelado](../../test/data/services/cart_cancellation_events_test.dart) |
| 3 | [Saldo após bipar](../../test/domain/usecases/add_item_separation_usecase_test.dart), [precisão](../../test/domain/models/stock_shortage_quantity_test.dart) e [cobertura por linha](../../test/domain/models/stock_shortage_coverage_test.dart) |
| 4 e 5 | [Total, destino e motivo](../../test/domain/usecases/stock_shortage/stock_shortage_use_case_test.dart) e [tela de registro e correção](../../test/ui/screens/stock_shortage_screen_test.dart) |
| 6 | [Recusa de QE na exclusão física](../../test/domain/usecases/delete_item_separation/delete_item_separation_usecase_test.dart) e [roteiro manual da lixeira](falta-estoque-teste-manual.md#uma-falta-em-produtos-separados) |
| 7 | [SP durante o F9](../../test/domain/usecases/add_item_separation_usecase_test.dart) e [F9 aguardando bipagens](../../test/domain/usecases/stock_shortage/stock_shortage_use_case_test.dart) |
| 8 e 9 | [Recuperação SP e cobertura](../../test/data/datasources/pending_scans_test.dart), [comando original F9](../../test/data/repositories/stock_shortage_repository_test.dart) e [releitura após falha e reinício](../../test/domain/usecases/stock_shortage/stock_shortage_use_case_test.dart) |
| 10 | [Recarga das telas e deduplicação](../../test/data/services/cart_cancellation_events_test.dart) e [persistência até ciência](../../test/data/datasources/recovery_inbox_test.dart) |

Veja os [comandos de teste](README.md#validação) e os [cenários manuais de recuperação](falta-estoque-teste-manual.md#casos-adicionais-de-recuperação-na-v51). O procedimento de suporte depende de verificação humana.
