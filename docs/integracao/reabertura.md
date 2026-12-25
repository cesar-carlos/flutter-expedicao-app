# F6 remoto, versão de edição e último uso

Os eventos pós-commit `separacao.carrinho.abrir.listen` e
`separacao.carrinho.reabrir.listen` trazem o recibo compacto. O coletor
relê o estágio e o documento para atualizar as telas. Só o desktop envia
a reabertura por F6.

No F6, o servidor volta os físicos do estágio de `FN` para `SP` na mesma
transação, sem alterar `QE`, `CA`, quantidades ou autoria. O móvel exige
um aviso com sessão, identificador de resposta e os seis campos do recibo.
Consulta todas as páginas do histórico do carrinho e só atualiza as telas
se o estágio anunciado for o último uso inequívoco, com carrinho ativo,
sem dados de finalização e com estágio e documento em `SEPARANDO`.
Se uma das consultas falhar, descarta o resultado parcial.

## Edição e reconexão

Confira os [requisitos de edição](requisitos.md). O picking e a lista editável revalidam o
estágio ao entrar, reconectar ou receber alteração. A consulta
`separacao.carrinho.edicao` recebe no `Where` empresa, separação, carrinho,
percurso e item do estágio. O servidor confere cadastro, documento, percurso
e todas as leituras do estágio. Um físico `FN` residual impede edição,
salvamento e cancelamento. Um setor sem saldo pode voltar ao picking se
houver uma leitura `SP` ou `QE` do estágio no setor ou sem setor definido.
As permissões de edição, salvamento e exclusão continuam independentes.

A consulta devolve `VersaoEdicao` com 64 dígitos hexadecimais maiúsculos.
O coletor compara a versão antes e depois de carregar os itens e após o
diálogo. O servidor volta a compará-la na transação. Uma nova reabertura
muda a versão mesmo se todos os itens forem iguais. Em conflito, confira o
estado e confirme de novo. O móvel não converte itens nem repete comandos.

## Como comprovar a reabertura

Na recuperação de salvamento, o coletor consulta a mesma chave com
`CodUsuario` e a versão persistida em `VersaoAnterior`. Somente
`Reaberto=true` comprova que o F6 sucedeu o salvamento daquela versão
pelo operador, mesmo se os itens já mudaram. A prova não vale para
cancelamento. Uma resposta sem o booleano `Reaberto` mantém a pendência.
Com `false`, continuam as verificações de foto, estado e autoria. Uma
confirmação anterior sem versão permanece bloqueada se o estágio estiver aberto.

Com `true`, o coletor ainda valida o ciclo atual. Se estiver aberto,
exige uma versão diferente da anterior e estável durante a releitura
dos itens e do histórico. Se outro operador já salvou ou cancelou após
o F6, confere o encerramento atual e a auditoria aplicável. A prova do
ciclo anterior permite que o novo ciclo tenha leituras diferentes.
