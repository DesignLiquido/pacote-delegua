#!/usr/bin/env bash
# Compila o `pacote` para cada alvo, com `zig cc`, e grava os arquivos de publicação em binarios/.
# Precisa do delegua-llvm, do zig e dos cabeçalhos da libcurl (só cabeçalhos).
#
# Uso: ferramentas/compilar-binarios.sh
# Variáveis:
#   ILC            compilador (padrão: delegua-llvm)
#   ALVOS          lista separada por espaços (padrão: todos)
#   CURL_INCLUDE   diretório que contém curl/curl.h (padrão: procurado em /usr/include)
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
ILC="${ILC:-delegua-llvm}"
ALVOS="${ALVOS:-linux-amd64 linux-arm64 darwin-amd64 darwin-arm64 windows-amd64 windows-arm64}"
saida="$raiz/binarios"
trabalho="$(mktemp -d)"
trap 'rm -rf "$trabalho"' EXIT

caminho_nativo() {
    if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi
}

# O `http` usa a libcurl no Linux e no macOS. Para ligar o executável basta saber o nome da
# biblioteca e os símbolos: este substituto vazio os declara, e o sistema do usuário carrega a
# libcurl dele. Sem versões de símbolos, serve para qualquer distribuição.
FUNCOES_CURL="curl_easy_cleanup curl_easy_getinfo curl_easy_init curl_easy_perform curl_easy_setopt
    curl_global_cleanup curl_global_init curl_slist_append curl_slist_free_all"

preparar_curl() {
    local alvo="$1" destino="$2" incluir="${CURL_INCLUDE:-}"
    mkdir -p "$destino/include" "$destino/lib"
    if [ -z "$incluir" ]; then
        incluir="$(find /usr/include -path '*/curl/curl.h' -print -quit 2>/dev/null)"
        [ -n "$incluir" ] || { echo "cabeçalhos da libcurl não encontrados; defina CURL_INCLUDE" >&2; exit 1; }
        incluir="$(dirname "$(dirname "$incluir")")"
    fi
    # Só o diretório curl/: o resto de /usr/include é do sistema que compila, não do alvo.
    cp -r "$incluir/curl" "$destino/include/"

    : > "$destino/curl.c"
    local funcao
    for funcao in $FUNCOES_CURL; do
        echo "void $funcao(void) {}" >> "$destino/curl.c"
    done
    local fonte lib
    fonte="$(caminho_nativo "$destino/curl.c")"
    lib="$(caminho_nativo "$destino/lib")"
    case "$alvo" in
        linux-amd64) zig cc -target x86_64-linux-gnu -shared -Wl,-soname,libcurl.so.4 "$fonte" -o "$lib/libcurl.so" ;;
        linux-arm64) zig cc -target aarch64-linux-gnu -shared -Wl,-soname,libcurl.so.4 "$fonte" -o "$lib/libcurl.so" ;;
        darwin-amd64) zig cc -target x86_64-macos -shared -install_name /usr/lib/libcurl.4.dylib "$fonte" -o "$lib/libcurl.dylib" ;;
        darwin-arm64) zig cc -target aarch64-macos -shared -install_name /usr/lib/libcurl.4.dylib "$fonte" -o "$lib/libcurl.dylib" ;;
    esac
}

rm -rf "$saida"
mkdir -p "$saida"
cd "$raiz"

for alvo in $ALVOS; do
    echo "== $alvo"
    extensao=""
    flags=""
    case "$alvo" in
        windows-*) extensao=".exe" ;;
        *)
            preparar_curl "$alvo" "$trabalho/$alvo"
            curl_alvo="$(caminho_nativo "$trabalho/$alvo")"
            flags="-I$curl_alvo/include -L$curl_alvo/lib"
            ;;
    esac

    nome="pacote-$alvo"
    rm -f "fontes/$nome$extensao"
    DELEGUA_FLAGS_C="$flags" $ILC fontes/pacote.delegua --alvo "$alvo" --compilador-c "zig cc" -o "$nome"
    [ -f "fontes/$nome$extensao" ] || { echo "$alvo: o executável não foi gerado" >&2; exit 1; }
    mv "fontes/$nome$extensao" "$saida/"
    rm -f "fontes/$nome.pdb" "fontes/$nome.lib"
done

cd "$saida"
sha256sum pacote-* > SHA256SUMS
cat SHA256SUMS
