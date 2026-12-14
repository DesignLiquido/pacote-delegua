# pacote-delegua

Ferramenta de linha de comando da Pacoteca, escrita em Delégua e compilada com o [delegua-llvm](https://github.com/DesignLiquido/delegua-llvm). 

## Instalação

### Windows (PowerShell)

```powershell
irm https://raw.githubusercontent.com/DesignLiquido/pacote-delegua/principal/instalar.ps1 | iex
```

O script baixa o executável correspondente à arquitetura (`amd64` ou `arm64`) a partir do último lançamento no GitHub, valida a soma `SHA-256`, instala em `%LOCALAPPDATA%\pacote\bin\pacote.exe` e adiciona o diretório ao `PATH` do usuário.

Para passar opções ao instalador (como diretório personalizado `-d` ou versão específica `-v`):

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/DesignLiquido/pacote-delegua/principal/instalar.ps1))) -d "C:\caminho\bin" -v "0.2.1"
```

### Linux e macOS (sh / bash)

```sh
curl -fsSL https://raw.githubusercontent.com/DesignLiquido/pacote-delegua/principal/instalar.sh | sh
```

O script baixa o executável correspondente ao sistema e à arquitetura (`linux-amd64`, `linux-arm64`, `darwin-amd64` ou `darwin-arm64`), valida a soma `SHA-256`, instala em `~/.local/bin/pacote` e adiciona o diretório ao perfil do shell, se necessário.

Para passar opções ao instalador (`-d`/`--dir`, `-v`/`--version`, `--no-path`):

```sh
curl -fsSL https://raw.githubusercontent.com/DesignLiquido/pacote-delegua/principal/instalar.sh | sh -s -- -d "$HOME/.local/bin" -v "0.2.1"
```

### Atualização

```sh
pacote atualizar-se              # instala a versão mais recente
pacote atualizar-se --verificar  # só informa se há uma versão mais recente
pacote atualizar-se --versao 0.2.1
```

O comando consulta o lançamento mais recente na API do GitHub e roda o script de instalação da tag dessa versão, que baixa o executável e valida o `SHA-256`. É substituído o primeiro `pacote` do PATH, ou o de `--diretorio`. O executável anterior é renomeado para `pacote.antigo` (`pacote.exe.antigo`) durante a instalação e restaurado se ela falhar. No Windows, onde um programa em execução não pode ser apagado, o `pacote.exe.antigo` é removido no próximo `pacote atualizar-se`.

## Módulos

| Arquivo | Conteúdo |
| --- | --- |
| `fontes/pacote.delegua` | Ponto de entrada do programa `pacote` |
| `fontes/cli.delegua` | Comandos `iniciar`, `instalar`, `atualizar`, `remover`, `executar`, `ambiente`, `buscar`, `info`, `autenticar`, `publicar`, `sincronizar`, `publicar-versao` e `atualizar-se`, com análise das opções e textos de ajuda |
| `fontes/autoatualizacao.delegua` | Comando `atualizar-se`: consulta o lançamento mais recente e troca o executável pelo do script de instalação da versão |
| `fontes/instalador.delegua` | Resolução e instalação em `pacotes/<realizacao>/<nome>`, `npm install` para pacotes com `pacoteNpm`, e gravação do `pacoteca.trava` |
| `fontes/resolvedor.delegua` | Resolução de dependências transitivas |
| `fontes/registro.delegua` | Cliente HTTP da pacoteca-api; o resolvedor pode usá-lo como fonte (`fonteDoRegistro`) |
| `fontes/git.delegua` | Instalação a partir do repositório git, fixada em um commit, e cópia de diretórios locais |
| `fontes/origem.delegua` | Dependências com origem: `local://` e `github://` |
| `fontes/manifesto.delegua` | Criação e edição do `pacoteca.jsonc`, preservando comentários e formatação |
| `fontes/executaveis.delegua` | Comandos oferecidos pelos pacotes instalados (`"executaveis"`), atalhos e scripts de ativação do ambiente em `pacotes/.bin` |
| `fontes/ambiente.delegua` | Comando `ambiente`: shell detectado, código de ativação e shell novo com o ambiente |
| `fontes/autenticacao.delegua` | Token em `~/.delegua/token` e retorno local do login pelo GitHub |
| `fontes/trava.delegua` | Leitura e gravação do `pacoteca.trava` |
| `fontes/modelos.delegua` | `pacoteca.jsonc` e respostas da pacoteca-api |
| `fontes/semver.delegua` | Versões semânticas: análise, comparação e texto |
| `fontes/restricao.delegua` | Restrições no estilo do npm (`^1.2`, `~1`, `>=1 <2`, `1.x`, `\|\|`) |
| `fontes/jsonc.delegua` | JSON com comentários, mais leitura tolerante de campos |
| `fontes/terminal.delegua` | Cores e barra de progresso no terminal |

## Projeto novo

```sh
pacote iniciar
pacote instalar liquido@github://DesignLiquido/liquido-delegua
```

`iniciar` cria o `pacoteca.jsonc`, e `instalar <pacote>` acrescenta o pacote a `"dependencias"`. O `iniciar` é opcional: sem `pacoteca.jsonc`, `instalar <pacote>` cria um com o nome do diretório (exceto com `--congelado`). São instaladas as realizações declaradas no `pacoteca.jsonc`; `--realizacao` escolhe uma.

`pacote atualizar [nome]` busca versões e commits mais recentes dentro do que o `pacoteca.jsonc` permite, e `pacote remover <nome>` tira uma dependência. Pacotes do `pacoteca.trava` que deixam de ser necessários são apagados de `pacotes/`, exceto os que têm alterações locais.

## Comandos dos pacotes

Um pacote declara comandos no `pacoteca.jsonc`, com o programa Delégua de cada um (relativo à raiz do pacote):

```jsonc
"executaveis": { "liquido": "fontes/ilc.delegua" }
```

Depois de instalado, `pacote executar liquido servir` roda o comando no diretório atual, e `pacote executar` lista os disponíveis. `pacote instalar` também grava atalhos em `pacotes/.bin` (`pacotes/.bin/liquido servir`), que precisam do `pacote` no PATH.

O interpretador é o da variável `PACOTE_INTERPRETADOR`; sem ela, o `deldel`, se estiver no PATH, e senão o `delegua`. Se dois pacotes oferecem o mesmo comando, vale o do pacote com o nome do comando; sem ele, é um erro. `ativar` e `desativar` são reservados.

### Ambiente

Com o ambiente ativado, os comandos dos pacotes ficam no PATH do shell, sem o `pacote executar`:

```sh
pacote ambiente shell          # abre um shell novo com o ambiente; sair (ou exit) para encerrar
liquido servir
```

Para ativar no próprio shell, de qualquer diretório do projeto:

```sh
eval "$(pacote ambiente ativar)"                          # sh, bash, zsh
pacote ambiente ativar | Out-String | Invoke-Expression    # PowerShell
liquido servir
desativar
```

Ou com os scripts, a partir da raiz do projeto:

```sh
. pacotes/.bin/ativar          # sh, bash, zsh
. .\pacotes\.bin\ativar.ps1    # PowerShell
pacotes\.bin\ativar            # cmd.exe
```

`pacote ambiente` mostra o projeto, se o ambiente está ativo, os comandos e como ativá-lo. O shell é detectado (no Windows, por palpite: Git Bash, PowerShell ou cmd.exe); `--shell` escolhe entre `sh`, `bash`, `zsh`, `powershell`, `pwsh` e `cmd`. O cmd.exe não avalia o código de outro programa: nele, use o `ativar.bat` ou o `pacote ambiente shell`.

O `pacote instalar` e o `pacote ambiente` gravam os scripts em `pacotes/.bin`. Eles põem `pacotes/.bin` no início do PATH, definem `PACOTE_AMBIENTE` com a raiz do projeto e mostram o nome do projeto no prompt (`PACOTE_SEM_PROMPT=1` evita). Ativar outro projeto desfaz o anterior, e `desativar` restaura o PATH e o prompt. Como os scripts guardam o caminho do projeto, depois de movê-lo rode `pacote ambiente` ou `pacote instalar` de novo.

Se a política de execução do PowerShell bloquear o `ativar.ps1`, use o `pacote ambiente ativar`, que não passa por ela, ou `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. O `pacote ambiente shell` abre o PowerShell com a política `Bypass` só para aquele processo.

## Binários e bibliotecas pré-compiladas

Um pacote com suporte à realização `llvm` pode declarar configuração de compilação no `pacoteca.jsonc`:

```jsonc
"compilacao": {
  "bibliotecaDinamica": true,
  "pontoEntradaBiblioteca": "fontes/lib.delegua",
  "executaveis": {
    "minha-cli": "fontes/cli.delegua"
  },
  "alvos": ["linux-amd64", "windows-amd64", "darwin-arm64"]
}
```

Quando o registro publica artefatos pré-compilados (`binarios`) para uma versão, `pacote instalar` (na realização `llvm`) baixa os correspondentes ao sistema e arquitetura atuais:

- **Executáveis** (`tipo: "executavel"`): salvos em `pacotes/.bin/<comando>` (sem o sufixo `-<alvo>`), com permissão de execução no Linux/macOS. O `pacote executar` executa o binário nativo diretamente, sem passar pelo interpretador, e o `gravarAtalhos` não o sobrescreve com atalho de script.
- **Bibliotecas dinâmicas** (ex.: `tipo: "biblioteca_dinamica"`): salvas em `pacotes/llvm/<nome>/lib/<alvo>/<arquivo>`.

Quando o registro informa o campo `sha256`, o download é feito em arquivo temporário e validado antes de ser salvo no destino; se o arquivo já estiver instalado com o mesmo `sha256`, o download é ignorado. Os binários também ficam registrados no `pacoteca.trava`, e executáveis nativos obsoletos são removidos de `pacotes/.bin` ao atualizar ou remover pacotes.

## Origem das dependências

No `pacoteca.jsonc`, o valor de uma dependência é uma restrição de versão, atendida pelo registro, ou a origem do pacote:

```jsonc
"dependencias": {
  "json": "^0.1.0",
  "lmht": "local://../lmht-delegua",
  "liquido": "github://DesignLiquido/liquido-delegua",
  "foles": "github://DesignLiquido/foles-delegua#principal"
}
```

O diretório ou repositório precisa ter um `pacoteca.jsonc` com o mesmo nome da dependência, uma versão e as realizações. As dependências dele também são instaladas, e as restrições de outros pacotes precisam aceitar a versão declarada. Se outro pacote declarar uma origem diferente para a mesma dependência, vale a do projeto; se o projeto não declarar nenhuma, é um conflito.

- **`local://caminho`**: caminho absoluto, ou relativo à raiz do projeto (num pacote local, relativo a ele). O diretório é copiado a cada `pacote instalar` em que mudou, sem `pacotes/`, `node_modules/` e os arquivos do `.gitignore`. Não é fixado no `pacoteca.trava`. Só o projeto e pacotes locais podem usá-lo.
- **`github://dono/repositorio[#referencia]`**: `referencia` é uma tag, um ramo ou um commit completo (padrão: o ramo padrão). O acesso é pelo `git` sobre HTTPS, com as credenciais já configuradas, inclusive para repositórios privados. O commit fica fixado no `pacoteca.trava`; para atualizar, use `pacote atualizar`. Esses pacotes não passam pela verificação de segurança da Pacoteca.

Na realização node, um pacote com `pacoteNpm` é instalado pelo npm a partir da própria origem.

## Compilação

```sh
delegua-llvm fontes/pacote.delegua -o pacote
```

O binário fica em `fontes/pacote` (`fontes/pacote.exe` no Windows).

A URL da pacoteca-api vem da variável `PACOTECA_URL` (padrão: `https://api.pacoteca.net`). O `git` precisa estar instalado e no PATH, e o `npm` para pacotes com `pacoteNpm`.

No terminal, a saída é colorida e `instalar`/`atualizar` mostram uma barra de progresso. Em arquivos, canais e CI, a saída é texto simples. `NO_COLOR` desliga as cores; `PACOTE_CORES=1` as liga fora de um terminal, e `PACOTE_CORES=0` as desliga.

### Executáveis de publicação

`ferramentas/compilar-binarios.sh` compila, com o [zig](https://ziglang.org), os executáveis de Linux, macOS e Windows (amd64 e arm64) em `binarios/`. No Linux e no macOS, eles usam a libcurl do sistema. O fluxo de trabalho `Binários` faz o mesmo e verifica cada um no seu sistema; com uma tag `vX.Y.Z` igual à versão de `fontes/cli.delegua`, publica automaticamente um lançamento com os executáveis e o `SHA256SUMS`.

## Testes

```sh
testes/executar.sh                        # testes de unidade
testes/fluxo.sh fontes/pacote delegua     # projeto Líquido de ponta a ponta (ou deldel)
testes/binario.sh binarios/pacote-linux-amd64
```

O primeiro script compila e executa cada `testes/*.teste.delegua`. Ele também inicia uma pacoteca-api falsa (`testes/utilitarios/pacoteca-api-falsa.js`, que precisa do Node.js) para os testes do cliente do registro. A variável `ILC` escolhe o compilador; o padrão é o comando `delegua-llvm`, instalado pelo pacote npm. Para usar um delegua-llvm local:

```sh
ILC="npx ts-node /caminho/delegua-llvm/fontes/ilc.ts" testes/executar.sh
```
