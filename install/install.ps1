# Instala ia-dev-kit para el usuario actual de Windows. No hace preguntas: todo va por parámetros,
# para que lo pueda ejecutar una persona o un agente.
#
#   powershell -ExecutionPolicy Bypass -File .\install\install.ps1
#   powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Plugins guardrails,client-policy,team -WithCkb
#   powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -WithOpenProject -OpenProjectUrl https://openproject.tu-empresa.com
#
# Qué hace:
#   1. Agrega el marketplace a Claude Code e instala los plugins elegidos (scope de usuario).
#   2. Fusiona los permisos de policy/user-settings.json en ~/.claude/settings.json (con respaldo).
#   3. Opcional: instala ckb (-WithCkb) y el MCP de OpenProject (-WithOpenProject).
param(
    [string[]]$Plugins = @('guardrails', 'client-policy', 'secrets', 'ckb', 'team'),
    [string]$Source = '__OWNER__/ia-dev-kit',
    [switch]$SkipPermissions,
    [switch]$WithCkb,
    [switch]$WithOpenProject,
    [string]$OpenProjectUrl
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$Plugins = @($Plugins -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$known = 'guardrails', 'client-policy', 'secrets', 'ckb', 'team'
foreach ($p in $Plugins) { if ($p -notin $known) { throw "Plugin desconocido: $p. Opciones: $($known -join ', ')" } }

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

Step 'Claude Code'
if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
    throw 'No se encontró el comando claude. Instala Claude Code primero: https://code.claude.com'
}
Write-Host (& claude --version)

Step "Marketplace ia-dev-kit ($Source)"
$list = (& claude plugin marketplace list 2>&1) -join "`n"
if ($list -match 'ia-dev-kit') {
    & claude plugin marketplace update ia-dev-kit
} else {
    & claude plugin marketplace add $Source
}
if ($LASTEXITCODE -ne 0) { throw 'No se pudo agregar el marketplace.' }

Step "Plugins: $($Plugins -join ', ')"
foreach ($p in $Plugins) {
    & claude plugin install "$p@ia-dev-kit" --scope user
    if ($LASTEXITCODE -ne 0) { Write-Warning "No se pudo instalar $p." }
}

if (-not $SkipPermissions) {
    Step 'Permisos base en ~/.claude/settings.json'
    $settingsPath = Join-Path $HOME '.claude\settings.json'
    $policy = Get-Content -Raw -LiteralPath (Join-Path $repo 'policy\user-settings.json') | ConvertFrom-Json
    if (Test-Path -LiteralPath $settingsPath) {
        $backup = "$settingsPath.bak-ia-dev-kit-$(Get-Date -Format yyyyMMdd-HHmmss)"
        Copy-Item -LiteralPath $settingsPath -Destination $backup
        Write-Host "Respaldo: $backup"
        $settings = Get-Content -Raw -LiteralPath $settingsPath | ConvertFrom-Json
    } else {
        New-Item -ItemType Directory -Force (Split-Path $settingsPath) | Out-Null
        $settings = New-Object psobject
    }
    if (-not $settings.PSObject.Properties['permissions']) { $settings | Add-Member permissions (New-Object psobject) }
    $added = 0
    foreach ($kind in 'allow', 'ask', 'deny') {
        $current = @()
        if ($settings.permissions.PSObject.Properties[$kind]) { $current = @($settings.permissions.$kind) }
        $merged = [System.Collections.ArrayList]@($current)
        foreach ($rule in $policy.permissions.$kind) { if ($merged -notcontains $rule) { [void]$merged.Add($rule); $added++ } }
        if ($settings.permissions.PSObject.Properties[$kind]) { $settings.permissions.$kind = @($merged) }
        else { $settings.permissions | Add-Member $kind @($merged) }
    }
    $json = $settings | ConvertTo-Json -Depth 50
    [IO.File]::WriteAllText($settingsPath, $json, (New-Object Text.UTF8Encoding($false)))
    Write-Host "Reglas nuevas: $added (las existentes no se tocan)."
}

if ($WithCkb) {
    Step 'ckb'
    if (Get-Command ckb -ErrorAction SilentlyContinue) {
        Write-Host "ckb ya está instalado: $(& ckb --version)"
    } else {
        Write-Host 'Instalando ckb con su instalador oficial (no pide permisos de administrador).'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command 'irm https://pub-207cb46a61074729a35cfce23b818773.r2.dev/install.ps1 | iex'
        Write-Host 'Abre una terminal nueva para que ckb quede en el PATH.'
    }
}
if ($Plugins -contains 'ckb' -and -not (Get-Command ckb -ErrorAction SilentlyContinue) -and -not $WithCkb) {
    Write-Warning 'El plugin ckb necesita el binario ckb. Vuelve a ejecutar con -WithCkb o instálalo aparte.'
}

if ($WithOpenProject) {
    Step 'MCP de OpenProject'
    $opArgs = @{ Agent = 'all' }
    if ($OpenProjectUrl) { $opArgs.Url = $OpenProjectUrl }
    & (Join-Path $repo 'mcp\openproject\install.ps1') @opArgs
}

# Quien ya tenía ckb conectado a mano tendría los hooks dos veces.
$userSettings = Join-Path $HOME '.claude\settings.json'
if ($Plugins -contains 'ckb' -and (Test-Path $userSettings) -and (Select-String -LiteralPath $userSettings -Pattern 'ckb(\.exe)?"? (context|capture)' -Quiet)) {
    Write-Warning 'Tu ~/.claude/settings.json ya tiene hooks de ckb. Quítalos o desinstala el plugin ckb para no ejecutarlos dos veces.'
}

Write-Host "`nListo. Abre una sesión nueva de Claude Code. Para revisar: /plugin y /permissions." -ForegroundColor Green
