# Backlog

## Mensagens de erro em português

- [x] **Erro 401 de token expirado/inválido em inglês** (`pacoteca-api`): ao executar comandos autenticados (ex.: `pacote sincronizar delegua`) com um token expirado, a mensagem exibida mistura português e inglês:
  ```text
  Erro: API retornou erro 401: token inválido: token has invalid claims: token is expired
  ```
  - Garantir que a mensagem exibida ao usuário seja inteiramente em português (ex.: sugerindo executar `pacote autenticar` novamente quando o token estiver expirado).
  - Origem da parte em inglês: `pacoteca-api` (`interno/autenticacao/jwt.go`, linhas 79 e 92), que encapsula o erro bruto do `golang-jwt` com `fmt.Errorf("token inválido: %w", err)`.

## `deldel` (`delegua-delegua`)

- [x] **Opção `-c <código>`**: permitir executar código Delégua passado diretamente pela linha de comando (ex.: `deldel -c "escreva('Olá mundo')"`), assim como o comando `delegua`.
- [x] **Modo LAIR (REPL)**: abrir um laço interativo de leitura, avaliação e impressão (LAIR) quando `deldel` for chamado sem argumentos, preservando o ambiente entre linhas.
