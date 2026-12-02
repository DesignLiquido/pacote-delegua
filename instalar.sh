#!/bin/sh
set -eu

RELEASES_BASE_URL="${PACOTE_RELEASES_URL:-https://github.com/DesignLiquido/pacote-delegua/releases}"
RELEASES_BASE_URL="${RELEASES_BASE_URL%/}"
TARGET_DIR="${HOME}/.local/bin"
CUSTOM_DIR=""
VERSION="latest"
SKIP_PATH=0

erro() {
    printf '%s\n' "$1" >&2
    exit 1
}

baixar_texto() {
    url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- "$url"
    else
        erro "Erro fatal: é necessário ter 'curl' ou 'wget' instalado."
    fi
}

baixar_arquivo() {
    url="$1"
    destino="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$destino"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$destino" "$url"
    else
        erro "Erro fatal: é necessário ter 'curl' ou 'wget' instalado."
    fi
}

calcular_sha256() {
    arquivo="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$arquivo" | awk '{print tolower($1)}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$arquivo" | awk '{print tolower($1)}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$arquivo" | awk '{print tolower($NF)}'
    else
        erro "Erro fatal: não foi encontrado 'sha256sum', 'shasum' nem 'openssl' para verificar o checksum."
    fi
}

adicionar_ao_perfil() {
    dir="$1"
    linha="export PATH=\"$dir:\$PATH\""
    atualizados=0

    for perfil in "${HOME}/.bashrc" "${HOME}/.zshrc" "${HOME}/.profile"; do
        if [ -f "$perfil" ] || [ "$perfil" = "${HOME}/.profile" ]; then
            if [ -f "$perfil" ] && grep -Fqs "$dir" "$perfil"; then
                continue
            fi
            printf '\n# pacote-delegua\n%s\n' "$linha" >> "$perfil"
            atualizados=1
        fi
    done

    if [ "$atualizados" -eq 1 ]; then
        printf 'Diretório %s adicionado ao PATH no perfil do shell.\n' "$dir"
        printf 'Reinicie o terminal ou execute: export PATH="%s:$PATH"\n' "$dir"
    fi
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        -d|--dir)
            [ "$#" -ge 2 ] || erro "Erro: falta o valor para a opção de diretório ($1)."
            CUSTOM_DIR="$2"
            shift 2
            ;;
        -v|--version|--versao)
            [ "$#" -ge 2 ] || erro "Erro: falta o valor para a opção de versão ($1)."
            VERSION="$2"
            shift 2
            ;;
        --no-path|--sem-path)
            SKIP_PATH=1
            shift
            ;;
        *)
            erro "Erro: opção desconhecida: $1"
            ;;
    esac
done

if [ -n "$CUSTOM_DIR" ]; then
    TARGET_DIR="$CUSTOM_DIR"
fi

# 1. Detectar sistema operacional e arquitetura
os_raw="$(uname -s)"
case "$os_raw" in
    Linux) os="linux" ;;
    Darwin) os="darwin" ;;
    *) erro "Erro fatal: sistema operacional não suportado ($os_raw)." ;;
esac

arch_raw="$(uname -m)"
case "$arch_raw" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) erro "Erro fatal: arquitetura de CPU não suportada ($arch_raw)." ;;
esac

asset_name="pacote-${os}-${arch}"

# 2. Definir URLs de lançamento e baixar SHA256SUMS
if [ "$VERSION" = "latest" ]; then
    download_base="${RELEASES_BASE_URL}/latest/download"
else
    case "$VERSION" in
        v*) tag="$VERSION" ;;
        *) tag="v${VERSION}" ;;
    esac
    download_base="${RELEASES_BASE_URL}/download/${tag}"
fi

sums_url="${download_base}/SHA256SUMS"
sums_content="$(baixar_texto "$sums_url")" || erro "Erro fatal: não foi possível baixar SHA256SUMS de ${sums_url}."

expected_sha256="$(printf '%s\n' "$sums_content" | awk -v alvo="$asset_name" '
    {
        nome = $2
        sub(/^\*/, "", nome)
        if (nome == alvo && $1 ~ /^[0-9a-fA-F]{64}$/) {
            print tolower($1)
            exit
        }
    }
')"

[ -n "$expected_sha256" ] || erro "Erro fatal: soma SHA-256 para '${asset_name}' não encontrada em SHA256SUMS."

# 3. Baixar binário em área temporária e verificar integridade
staging_dir="$(mktemp -d)"
trap 'rm -rf "$staging_dir"' EXIT INT TERM

staging_file="${staging_dir}/${asset_name}"
binary_url="${download_base}/${asset_name}"

printf 'Baixando %s...\n' "$asset_name"
baixar_arquivo "$binary_url" "$staging_file" || erro "Erro fatal: falha ao baixar o binário de ${binary_url}."

actual_sha256="$(calcular_sha256 "$staging_file")"
if [ "$actual_sha256" != "$expected_sha256" ]; then
    erro "Interrupção de segurança: verificação de checksum SHA-256 falhou. O arquivo pode estar corrompido ou comprometido."
fi

# 4. Instalar binário
mkdir -p "$TARGET_DIR"
binary_path="${TARGET_DIR}/pacote"
cp "$staging_file" "$binary_path"
chmod 755 "$binary_path"

# 5. Configurar PATH se necessário
if [ "$SKIP_PATH" -eq 0 ]; then
    case ":${PATH:-}:" in
        *":${TARGET_DIR}:"*) ;;
        *) adicionar_ao_perfil "$TARGET_DIR" ;;
    esac
fi

printf 'pacote instalado em %s\n' "$binary_path"
if installed_version="$("$binary_path" --version 2>/dev/null)"; then
    [ -n "$installed_version" ] && printf 'Versão instalada: %s\n' "$installed_version"
fi
