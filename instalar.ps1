$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
if ($ExecutionContext.SessionState.LanguageMode -ne 'ConstrainedLanguage') {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    } catch {
        # Ignora falha; TLS 1.2 já pode ser o padrão ou não pode ser alterado.
    }
}

$hasPath = ($null -ne $MyInvocation.MyCommand) -and ($null -ne $MyInvocation.MyCommand.PSObject.Properties['Path'])
$scriptPath = if ($hasPath) { $MyInvocation.MyCommand.Path } else { $null }
$isSourced = [string]::IsNullOrEmpty($scriptPath) -or ($MyInvocation.InvocationName -eq '.')

$script:stagingPayload = $null
$script:installExitCode = 0

function Exit-WithFailure {
    param([string]$Message)

    if ($isSourced) {
        throw $Message
    } else {
        $script:installExitCode = 1
    }
}

function Add-ToUserPath {
    param([string]$Directory)

    $normalizedTarget = $Directory.TrimEnd('\', '/')
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $existingEntries = if ([string]::IsNullOrEmpty($userPath)) { @() } else { $userPath -split ';' }

    $alreadyInUserPath = $false
    foreach ($entry in $existingEntries) {
        if (-not [string]::IsNullOrWhiteSpace($entry) -and ($entry.TrimEnd('\', '/') -ieq $normalizedTarget)) {
            $alreadyInUserPath = $true
            break
        }
    }

    if (-not $alreadyInUserPath) {
        $nonEmptyEntries = @($existingEntries | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $newUserPath = ($nonEmptyEntries + $Directory) -join ';'
        [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
        Write-Host "Diretório adicionado ao PATH do usuário: $Directory"
    }

    $sessionEntries = if ([string]::IsNullOrEmpty($env:PATH)) { @() } else { $env:PATH -split ';' }
    $alreadyInSession = $false
    foreach ($entry in $sessionEntries) {
        if (-not [string]::IsNullOrWhiteSpace($entry) -and ($entry.TrimEnd('\', '/') -ieq $normalizedTarget)) {
            $alreadyInSession = $true
            break
        }
    }
    if (-not $alreadyInSession) {
        $env:PATH = if ([string]::IsNullOrEmpty($env:PATH)) { $Directory } else { "$Directory;$env:PATH" }
    }
}

function Invoke-Install {
    param($ScriptArgs)

    $RELEASES_BASE_URL = if (-not [string]::IsNullOrWhiteSpace($env:PACOTE_RELEASES_URL)) {
        $env:PACOTE_RELEASES_URL.TrimEnd('/')
    } else {
        "https://github.com/DesignLiquido/pacote-delegua/releases"
    }
    $TARGET_DIR = Join-Path $env:LOCALAPPDATA "pacote\bin"
    $CUSTOM_DIR = ""
    $VERSION = "latest"
    $SKIP_PATH = $false

    for ($i = 0; $i -lt $ScriptArgs.Count; $i++) {
        $arg = $ScriptArgs[$i]
        if ($arg -eq "-d" -or $arg -eq "--dir") {
            if ($i + 1 -lt $ScriptArgs.Count) {
                $CUSTOM_DIR = $ScriptArgs[$i + 1]
                $i++
            } else {
                Write-Error "Erro: falta o valor para a opção de diretório ($arg)." -ErrorAction Continue
                Exit-WithFailure "Erro: falta o valor para a opção de diretório."; return
            }
        } elseif ($arg -eq "-v" -or $arg -eq "--version" -or $arg -eq "--versao") {
            if ($i + 1 -lt $ScriptArgs.Count) {
                $VERSION = $ScriptArgs[$i + 1]
                $i++
            } else {
                Write-Error "Erro: falta o valor para a opção de versão ($arg)." -ErrorAction Continue
                Exit-WithFailure "Erro: falta o valor para a opção de versão."; return
            }
        } elseif ($arg -eq "--no-path" -or $arg -eq "--sem-path") {
            $SKIP_PATH = $true
        } else {
            Write-Error "Erro: opção desconhecida: $arg" -ErrorAction Continue
            Exit-WithFailure "Erro: opção desconhecida: $arg"; return
        }
    }

    if ($CUSTOM_DIR -ne "") { $TARGET_DIR = $CUSTOM_DIR }
    $binaryPath = Join-Path $TARGET_DIR "pacote.exe"

    # 1. Detectar arquitetura
    $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    if ($arch -eq "AMD64") {
        $assetName = "pacote-windows-amd64.exe"
    } elseif ($arch -eq "ARM64") {
        $assetName = "pacote-windows-arm64.exe"
    } else {
        Write-Error "Erro fatal: arquitetura de CPU não suportada ($arch)." -ErrorAction Continue
        Exit-WithFailure "Erro fatal: arquitetura de CPU não suportada."; return
    }

    # 2. Definir URLs de lançamento e baixar SHA256SUMS
    if ($VERSION -eq "latest") {
        $downloadBase = "$RELEASES_BASE_URL/latest/download"
    } else {
        $tag = if ($VERSION.StartsWith("v")) { $VERSION } else { "v$VERSION" }
        $downloadBase = "$RELEASES_BASE_URL/download/$tag"
    }

    $ProgressPreference = 'SilentlyContinue'
    $sumsUrl = "$downloadBase/SHA256SUMS"
    try {
        $sumsResponse = Invoke-WebRequest -Uri $sumsUrl -UseBasicParsing
        $sumsContent = if ($sumsResponse.Content -is [byte[]]) {
            [System.Text.Encoding]::UTF8.GetString($sumsResponse.Content)
        } else {
            [string]$sumsResponse.Content
        }
    } catch {
        Write-Error "Erro fatal: não foi possível baixar SHA256SUMS de $sumsUrl." -ErrorAction Continue
        Write-Error "Detalhes: $_" -ErrorAction Continue
        Exit-WithFailure "Erro fatal: falha ao baixar SHA256SUMS."; return
    }

    $expectedSha256 = $null
    foreach ($line in ($sumsContent -split "`r?`n")) {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?([^\s]+)\s*$') {
            if ($Matches[2] -eq $assetName) {
                $expectedSha256 = $Matches[1].ToLower()
                break
            }
        }
    }
    if ($null -eq $expectedSha256) {
        Write-Error "Erro fatal: soma SHA-256 para '$assetName' não encontrada em SHA256SUMS." -ErrorAction Continue
        Exit-WithFailure "Erro fatal: checksum não encontrado em SHA256SUMS."; return
    }

    # 3. Baixar binário em área temporária e verificar integridade
    $stagingDir = Join-Path $env:LOCALAPPDATA "pacote\staging"
    try {
        if (-not (Test-Path $stagingDir)) { New-Item -ItemType Directory -Path $stagingDir -Force | Out-Null }
    } catch {
        Write-Error "Erro fatal: falha ao criar diretório temporário em $stagingDir." -ErrorAction Continue
        Write-Error "Detalhes: $_" -ErrorAction Continue
        Exit-WithFailure "Erro fatal: falha ao criar diretório temporário."; return
    }

    $localStagingPayload = Join-Path $stagingDir "pacote.exe"
    $script:stagingPayload = $localStagingPayload
    $binaryUrl = "$downloadBase/$assetName"

    Write-Host "Baixando $assetName..."
    try {
        Invoke-WebRequest -Uri $binaryUrl -OutFile $localStagingPayload -UseBasicParsing
    } catch {
        Write-Error "Erro fatal: falha ao baixar o binário de $binaryUrl." -ErrorAction Continue
        Write-Error "Detalhes: $_" -ErrorAction Continue
        Exit-WithFailure "Erro fatal: falha ao baixar o binário."; return
    }

    $hash = $null
    if ($ExecutionContext.SessionState.LanguageMode -ne 'ConstrainedLanguage') {
        try {
            $hash = (Get-FileHash $localStagingPayload -Algorithm SHA256).Hash.ToLower()
        } catch {
            # Ignora e usa certutil como alternativa
        }
    }
    if ($null -eq $hash) {
        try {
            $certutilOut = certutil -hashfile $localStagingPayload SHA256
            if ($LASTEXITCODE -eq 0 -and $certutilOut.Count -ge 2) {
                $hash = ($certutilOut[1] -replace '\s').ToLower()
            }
        } catch {
            # Ignora
        }
    }
    if ($null -eq $hash) {
        Write-Error "Erro fatal: não foi possível calcular o hash SHA-256 do arquivo baixado." -ErrorAction Continue
        Exit-WithFailure "Erro fatal: falha ao calcular o hash SHA-256."; return
    }
    if ($hash -ne $expectedSha256) {
        Write-Error "Interrupção de segurança: verificação de checksum SHA-256 falhou. O arquivo pode estar corrompido ou comprometido." -ErrorAction Continue
        Exit-WithFailure "Verificação de checksum SHA-256 falhou."; return
    }

    # 4. Instalar binário e desbloquear
    try {
        if (-not (Test-Path $TARGET_DIR)) { New-Item -ItemType Directory -Path $TARGET_DIR -Force | Out-Null }
        Copy-Item -Path $localStagingPayload -Destination $binaryPath -Force
        Unblock-File -Path $binaryPath -ErrorAction SilentlyContinue
    } catch {
        Write-Error "Erro de escrita: permissão negada ou falha ao gravar o binário em $binaryPath." -ErrorAction Continue
        Write-Error "Verifique as permissões ou se 'pacote.exe' está em execução no momento." -ErrorAction Continue
        Write-Error "Detalhes: $_" -ErrorAction Continue
        Exit-WithFailure "Erro fatal: falha ao instalar o binário."; return
    }

    # 5. Configurar PATH do usuário e da sessão atual
    if (-not $SKIP_PATH) {
        try {
            Add-ToUserPath -Directory $TARGET_DIR
        } catch {
            Write-Warning "Não foi possível atualizar o PATH automaticamente: $_"
            Write-Warning "Adicione manualmente ao PATH: $TARGET_DIR"
        }
    }

    Write-Host "pacote instalado em $binaryPath"
    try {
        $installedVersion = & $binaryPath --version
        if (-not [string]::IsNullOrWhiteSpace($installedVersion)) {
            Write-Host "Versão instalada: $installedVersion"
        }
    } catch {
        # Binário copiado com sucesso; ignora falha eventual na verificação de versão.
    }

    $script:installExitCode = 0
    return
}

$script:installExitCode = 0
try {
    Invoke-Install $args
} finally {
    if ($null -ne $script:stagingPayload -and (Test-Path $script:stagingPayload)) {
        Remove-Item $script:stagingPayload -Force
    }
}
$exitCode = $script:installExitCode

if ($exitCode -ne 0) {
    if ($isSourced) {
        throw "Erro fatal: a instalação falhou."
    } else {
        exit $exitCode
    }
}
