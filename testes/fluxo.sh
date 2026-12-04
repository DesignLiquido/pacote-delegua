#!/usr/bin/env bash
# Teste de ponta a ponta: cria um projeto Líquido com o `pacote`, instala as dependências do
# GitHub, gera a aplicação, e confere as respostas do servidor. Precisa de rede, git e curl.
#
# Uso: testes/fluxo.sh <programa pacote> <interpretador>
#   ex.: testes/fluxo.sh fontes/pacote delegua
# Variável: PORTA (padrão: 3917).
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "uso: $0 <programa pacote> <interpretador>" >&2
    exit 2
fi
pacote="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
export PACOTE_INTERPRETADOR="$2"
export LIQUIDO_DELEGUA="$2" LIQUIDO_INTERPRETADOR="$2"
# O registro não é usado: tudo vem do GitHub.
export PACOTECA_URL="http://127.0.0.1:1"
porta="${PORTA:-3917}"

base="$(mktemp -d)"
pid_servidor=""

# Também encerra a aplicação iniciada pelo servidor: no Windows, os processos filhos não são
# encerrados com o pai.
encerrar() {
    if [ -n "$pid_servidor" ]; then
        case "$(uname -s)" in
            MINGW*|MSYS*|CYGWIN*)
                taskkill //F //T //PID "$(cat "/proc/$pid_servidor/winpid")" >/dev/null 2>&1 || true ;;
            *)
                kill -- "-$pid_servidor" 2>/dev/null || true ;;
        esac
        wait "$pid_servidor" 2>/dev/null || true
    fi
    cd /
    rm -rf "$base" || true
}
trap encerrar EXIT

falhar() {
    echo "fluxo: $1" >&2
    if [ -f "$base/servidor.log" ]; then
        echo "--- saída do servidor" >&2
        cat "$base/servidor.log" >&2
    fi
    exit 1
}

contem() {
    grep -qF -- "$2" <<<"$1" || falhar "$3: esperado '$2' em: $1"
}

mkdir "$base/projeto"
cd "$base/projeto"

echo "== iniciar e instalar"
"$pacote" iniciar
# O `iniciar` declara só a realização llvm. O delegua (delegua-node) lê os pacotes de
# pacotes/node e o deldel, de pacotes/llvm: o projeto declara as duas.
grep -qF '"realizacoes": ["llvm"],' pacoteca.jsonc || falhar "pacoteca.jsonc sem \"realizacoes\": [\"llvm\"]: $(cat pacoteca.jsonc)"
sed 's/"realizacoes": \["llvm"\],/"realizacoes": ["node", "llvm"],/' pacoteca.jsonc > "$base/pacoteca.jsonc"
mv "$base/pacoteca.jsonc" pacoteca.jsonc
"$pacote" instalar "liquido@github://DesignLiquido/liquido-delegua"
contem "$(cat pacoteca.jsonc)" '"liquido": "github://DesignLiquido/liquido-delegua"' "pacoteca.jsonc"
[ -f pacoteca.trava ] || falhar "pacoteca.trava não foi criado"
for nome in liquido delprops foles lmht; do
    [ -d "pacotes/node/$nome" ] || falhar "pacotes/node/$nome não foi instalado"
    [ -d "pacotes/llvm/$nome" ] || falhar "pacotes/llvm/$nome não foi instalado"
done
contem "$("$pacote" executar)" "liquido" "comandos dos pacotes"

echo "== instalar de novo, a partir da trava"
cp pacoteca.trava "$base/trava-antes"
rm -rf pacotes
"$pacote" instalar
cmp pacoteca.trava "$base/trava-antes" || falhar "a segunda instalação mudou o pacoteca.trava"

echo "== liquido novo, no ambiente ativado"
# Os atalhos chamam `pacote`, que precisa estar no PATH.
mkdir "$base/bin"
printf '#!/usr/bin/env sh\nexec "%s" "$@"\n' "$pacote" > "$base/bin/pacote"
chmod +x "$base/bin/pacote"
(
    PATH="$base/bin:$PATH"
    . pacotes/.bin/ativar
    [ -n "${PACOTE_AMBIENTE:-}" ] || falhar "ativar não definiu PACOTE_AMBIENTE"
    command -v liquido >/dev/null || falhar "liquido não está no PATH do ambiente"
    liquido novo . --arquetipo mvc
    desativar
    if command -v liquido >/dev/null 2>&1; then
        falhar "liquido continua no PATH depois de desativar"
    fi
)
for arquivo in configuracao.delprops rotas/inicial.delegua visoes/inicial.lmht estilos/principal.foles; do
    [ -f "$arquivo" ] || falhar "$arquivo não foi criado"
done
echo "liquido.roteador.porta=$porta" > "$base/porta"
sed "/^ *liquido\.roteador\.porta/d" configuracao.delprops > "$base/configuracao"
cat "$base/configuracao" <(echo) "$base/porta" > configuracao.delprops

printf '%s\n' \
    'liquido.rotaGet(funcao(requisicao, resposta) {' \
    '    resposta.json({ "id": requisicao.parametros["id"], "soma": 1 + 2 })' \
    '})' > 'rotas/teste.delegua'
mkdir rotas/itens
mv rotas/teste.delegua 'rotas/itens/[id].delegua'

echo "== liquido servir"
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) "$pacote" executar liquido servir >"$base/servidor.log" 2>&1 & ;;
    # Grupo de processos próprio, para encerrar também a aplicação.
    *) set -m; "$pacote" executar liquido servir >"$base/servidor.log" 2>&1 & set +m ;;
esac
pid_servidor=$!

pronto=""
for _ in $(seq 1 120); do
    if curl -s -o /dev/null -m 5 "http://127.0.0.1:$porta/"; then
        pronto=sim
        break
    fi
    kill -0 "$pid_servidor" 2>/dev/null || falhar "o servidor terminou antes de responder"
    sleep 0.5
done
[ -n "$pronto" ] || falhar "o servidor não respondeu na porta $porta"

requisitar() {
    curl -sS -m 20 -w '\n%{http_code}' "http://127.0.0.1:$porta$1"
}

resposta="$(requisitar /)"
[ "$(tail -1 <<<"$resposta")" = 200 ] || falhar "/ respondeu $(tail -1 <<<"$resposta")"
contem "$resposta" "Olá, mundo!" "página inicial"
resposta="$(requisitar /itens/42)"
[ "$(tail -1 <<<"$resposta")" = 200 ] || falhar "/itens/42 respondeu: $resposta"
contem "$resposta" '42' "parâmetro do caminho"
grep -Eq '"soma": ?3' <<<"$resposta" || falhar "/itens/42 respondeu: $resposta"
resposta="$(requisitar /nao-existe)"
[ "$(tail -1 <<<"$resposta")" = 404 ] || falhar "/nao-existe respondeu $(tail -1 <<<"$resposta")"
resposta="$(requisitar /css/principal.css)"
[ "$(tail -1 <<<"$resposta")" = 200 ] || falhar "/css/principal.css respondeu $(tail -1 <<<"$resposta")"

echo "fluxo: passou ($PACOTE_INTERPRETADOR)"
