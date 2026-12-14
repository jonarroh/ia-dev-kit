# Instala el MCP de OpenProject para el usuario actual de Windows.
#   1. Verifica Node.js 22+ e instala dependencias (npm ci).
#   2. Pide el token API con entrada oculta y lo guarda cifrado con DPAPI (setup.ps1),
#      salvo que ya exista una credencial y no se pase -ResetCredential.
#   3. Comprueba la conexión autenticada (launch.ps1 -Check).
#   4. Registra el servidor en Claude Code y/o Codex (scope de usuario). En Claude Code usa por defecto
#      un solo servidor HTTP local compartido por todas las sesiones (tarea programada al iniciar sesión).
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\mcp\openproject\install.ps1
#   powershell -ExecutionPolicy Bypass -File .\mcp\openproject\install.ps1 -Agent claude -ResetCredential
param(
    [ValidateSet('all', 'claude', 'codex', 'none')][string]$Agent = 'all',
    [string]$Url,
    [ValidateSet('http', 'stdio')][string]$ClaudeMode = 'http',
    [int]$Port = 7071,
    [switch]$ResetCredential
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$launch = (Join-Path $here 'launch.ps1') -replace '\\', '/'
$credPath = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'OpenProjectMcp/credentials.json'

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

Step 'Node.js'
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) { throw 'No se encontró Node.js. Instala Node.js 22 o superior (winget install OpenJS.NodeJS.LTS) y vuelve a ejecutar.' }
$major = [int]((& node -p 'process.versions.node.split(".")[0]').Trim())
if ($major -lt 22) { throw "Se requiere Node.js 22 o superior; tienes la versión $major." }
Write-Host "Node.js $(& node --version)"

Step 'Dependencias (npm ci)'
Push-Location $here
try {
    & npm ci --no-audit --no-fund --loglevel=error
    if ($LASTEXITCODE -ne 0) { throw 'npm ci falló.' }
} finally { Pop-Location }

Step 'Credencial de OpenProject'
if ((Test-Path -LiteralPath $credPath) -and -not $ResetCredential) {
    Write-Host 'Ya hay una credencial guardada; se reutiliza. Usa -ResetCredential para reemplazarla.'
} else {
    Write-Host 'Obtén tu token en OpenProject: Mi cuenta → Tokens de acceso → API.'
    & (Join-Path $here 'setup.ps1') -Url $Url
}

Step 'Comprobación de conexión'
& powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $launch -Check
if ($LASTEXITCODE -ne 0) { throw 'La comprobación falló. Revisa el token (o ejecuta de nuevo con -ResetCredential).' }

$serverArgs = @('powershell.exe', '-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $launch)

if ($Agent -in 'all', 'claude') {
    Step 'Registro en Claude Code'
    if (Get-Command claude -ErrorAction SilentlyContinue) {
        & claude mcp remove openproject --scope user 2>$null | Out-Null
        $mode = $ClaudeMode
        if ($mode -eq 'http') {
            # Un solo proceso para todas las sesiones de Claude Code: una tarea programada lo
            # levanta al iniciar sesión y launch.ps1 -Http no arranca otro si el puerto ya escucha.
            try {
                $launchWin = Join-Path $here 'launch.ps1'
                $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$launchWin`" -Http -Port $Port"
                $trigger = New-ScheduledTaskTrigger -AtLogOn -User ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
                $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
                Register-ScheduledTask -TaskPath '\ia-dev-kit\' -TaskName 'OpenProject MCP' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
                & powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $launch -Http -Port $Port
                if ($LASTEXITCODE -ne 0) { throw 'El servidor HTTP no arrancó.' }
                $localToken = (Get-Content -LiteralPath (Join-Path (Split-Path $credPath) 'local-token') -Raw).Trim()
                & claude mcp add --transport http openproject "http://127.0.0.1:$Port/mcp" --header "Authorization: Bearer $localToken" --scope user | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'claude mcp add falló.' }
                Write-Host "Servidor compartido en http://127.0.0.1:$Port/mcp (tarea programada \ia-dev-kit\OpenProject MCP)."
            } catch {
                Write-Warning "No se pudo usar el modo compartido ($($_.Exception.Message)). Se registra en modo stdio: un proceso por sesión."
                $mode = 'stdio'
            }
        }
        if ($mode -eq 'stdio') {
            & claude mcp add openproject --scope user -- @serverArgs
            if ($LASTEXITCODE -ne 0) { Write-Warning 'No se pudo registrar en Claude Code.' }
        }
    } else { Write-Host 'Claude Code no está instalado; se omite.' }
}

if ($Agent -in 'all', 'codex') {
    Step 'Registro en Codex'
    if (Get-Command codex -ErrorAction SilentlyContinue) {
        & codex mcp remove openproject 2>$null | Out-Null
        & codex mcp add openproject -- @serverArgs
        if ($LASTEXITCODE -ne 0) { Write-Warning 'No se pudo registrar en Codex.' }
    } else { Write-Host 'Codex no está instalado; se omite.' }
}

Write-Host "`nListo. Abre una sesión nueva del agente y pide, por ejemplo: «Usa OpenProject para mostrar mis proyectos»." -ForegroundColor Green
Write-Host "Si mueves esta carpeta, vuelve a ejecutar install.ps1: el registro guarda la ruta absoluta de launch.ps1."
