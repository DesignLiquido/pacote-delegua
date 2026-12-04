#!/usr/bin/env bash
# Verificação rápida de um executável publicado: versão, ajuda, projeto novo, HTTP (com a
# pacoteca-api falsa) e instalação de um pacote do GitHub. Precisa de Node.js, git e rede.
#
# Uso: testes/binario.sh <programa pacote> [versão esperada]
set -euo pipefail

raiz="$(cd "$(dirname "$0")" && pwd)"
pacote="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
versao="${2:-}"

base="$(mktemp -d)"
arquivo_porta="$base/porta"
node "$raiz/utilitarios/pacoteca-api-falsa.js" "$arquivo_porta" &
pid_servidor=$!
trap 'kill "$pid_servidor" 2>/dev/null || true; cd /; rm -rf "$base" || true' EXIT

falhar() {
    echo "binario: $1" >&2
    exit 1
}

for _ in $(seq 1 100); do
    [ -s "$arquivo_porta" ] && break
    sleep 0.1
done
[ -s "$arquivo_porta" ] || falhar "não foi possível iniciar a pacoteca-api falsa"
export PACOTECA_URL="http://127.0.0.1:$(cat "$arquivo_porta")"

obtida="$("$pacote" --version | tr -d '\r')"
echo "$obtida"
if [ -n "$versao" ] && [ "$obtida" != "pacote $versao" ]; then
    falhar "versão esperada: $versao"
fi
ajuda="$("$pacote" --help)"
grep -q instalar <<<"$ajuda" || falhar "ajuda"

mkdir "$base/projeto"
cd "$base/projeto"
"$pacote" iniciar
[ -f pacoteca.jsonc ] || falhar "pacoteca.jsonc não foi criado"

busca="$("$pacote" buscar mat)"
grep -q mat <<<"$busca" || falhar "busca no registro"

"$pacote" instalar "lmht@github://DesignLiquido/lmht-delegua"
[ -f pacotes/llvm/lmht/pacoteca.jsonc ] || falhar "o pacote não foi instalado"
[ -f pacoteca.trava ] || falhar "pacoteca.trava não foi criado"

echo "binario: passou"
