# Abertura transacional

Atualize o servidor antes do mobile. Para iniciar um documento em
`AGUARDANDO` ou retomar um em `SEPARANDO` com percurso existente, envie `separacao.iniciar` com a sessão atual, `ResponseIn`
exclusivo e uma linha em `Mutation` com `CodEmpresa`, `CodSepararEstoque`,
`CodUsuario` e `CodSetorEstoque`. Setor zero é exclusivo da abertura manual
sem setor. A fila automática sempre exige setor positivo. A resposta repete
as quatro chaves e inclui `CodCarrinhoPercurso` positivo e `Situacao` igual a
`SEPARANDO`. Confira o documento e o percurso por leitura antes de prosseguir.
Na retomada, o recibo deve identificar o mesmo percurso encontrado na consulta.
Se a resposta se perder, releia os dados e aguarde nova ação explícita.
Encontrar o percurso aberto por si só não autoriza continuar.

O fluxo se aplica ao percurso de separação (`SE`), inclusive quando o
documento vem de orçamento (`OB`) ou compra (`CP`). A conferência (`CO`)
mantém seu fluxo. O início do percurso continua separado da abertura.

## Reserva do carrinho e conferência do recibo

A inclusão exige documento em `SEPARANDO` e um único percurso `SE` em
`EM SEPARACAO` na empresa e no documento selecionados. O percurso deve
corresponder ao consultado ou iniciado. Em início concorrente, atualize
a separação antes de prosseguir.

1. Confirme carrinho ativo e `LIBERADO` e o vínculo do operador.
2. Consulte `separacao.carrinho.contexto` com `Where` contendo apenas
   `[{"key":"CodEmpresa","value":1},{"key":"CodCarrinho","value":3}]`,
   com os códigos reais. Exija uma linha em `Data` com os dois códigos
   correspondentes e `VersaoCarrinho` de 64 caracteres hexadecimais maiúsculos.
3. Após consultar a versão, confira novamente a sessão e o vínculo do setor.
   O servidor exige cadastro único do operador na empresa e vínculo único do
   próprio operador para setor positivo. Setor nulo ou zero preserva a
   abertura administrativa. Na mesma sessão, envie `separacao.carrinho.abrir`
   uma vez. A lista `Mutation` contém um objeto com `CodEmpresa`, `CodSepararEstoque`,
   `CodCarrinho`, `CodCarrinhoPercurso`, `CodUsuario` (inteiros positivos)
   e a versão intacta em `VersaoCarrinho`. O servidor valida o negócio,
   resolve o estágio, o usuário e o horário e grava a reserva e o estágio juntos.
4. O recibo em `Mutation` contém uma única linha com os quatro códigos de
   identificação, sem `CodUsuario`, mais `ItemCarrinhoPercurso` (cinco
   dígitos, com valor diferente de `00000`) e `Situacao=SEPARANDO`. Confira o cadastro,
   o documento, o percurso, o estágio exato, o operador e o último uso antes
   de entrar no picking. A atualização da lista só pode abrir esse estágio.

Em `50090`, confira situação, vínculo e permissões. Em `50092`, confira o
histórico e a versão. Após timeout, reconexão ou recibo divergente, releia
o estado e recarregue a separação. Mesmo com estágio aberto, a releitura
isolada não confirma a autoria do comando. Se a resposta do início se
perder, confira documento e percurso e aguarde nova ação antes de abrir
um carrinho. O coletor exige nova leitura para outra inclusão, sem
repetir a gravação nem usar CRUD como alternativa.

Para tratar os avisos de abertura e reabertura, veja [F6 e versão de edição](reabertura.md).
