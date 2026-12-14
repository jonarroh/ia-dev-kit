param([switch]$Check, [switch]$Http, [switch]$Stop, [int]$Port = 7071)
$ErrorActionPreference = 'Stop'
$configDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'OpenProjectMcp'
$configPath = Join-Path $configDir 'credentials.json'
$tokenPath = Join-Path $configDir 'local-token'
$logPath = Join-Path $configDir 'http.log'

function Get-HttpServerProcess {
    Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
        Where-Object { $_.CommandLine -like '*openproject*server.mjs*--http*' }
}
function Test-Listening([int]$P) {
    $client = New-Object Net.Sockets.TcpClient
    try { return $client.ConnectAsync('127.0.0.1', $P).Wait(300) -and $client.Connected } catch { return $false } finally { $client.Dispose() }
}

if ($Stop) {
    # Sin estado de aplicación: terminarlo no pierde nada.
    Get-HttpServerProcess | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    exit 0
}
# Modo compartido idempotente: si ya hay alguien escuchando, no se lanza otro.
if ($Http -and (Test-Listening $Port)) { exit 0 }

try {
    . (Join-Path $PSScriptRoot 'credentials.ps1')
    if (-not (Test-Path -LiteralPath $configPath)) { throw 'Ejecuta mcp/openproject/install.ps1 (o setup.ps1) en una consola local para guardar el token.' }
    $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    if ($config.encryption -ne 'windows-dpapi-utf16-v1') { throw 'Formato de credencial no compatible. Ejecuta setup.ps1 de nuevo.' }
    $env:OPENPROJECT_API_KEY = Unprotect-OpenProjectToken $config.token
    $env:OPENPROJECT_URL = $config.url
    if ($Check) { & node (Join-Path $PSScriptRoot 'check.mjs'); $result = $LASTEXITCODE }
    elseif ($Http) {
        # Token local: solo autoriza al proceso de loopback; vive en la carpeta con ACL del usuario (setup.ps1).
        if (-not (Test-Path -LiteralPath $tokenPath)) {
            $bytes = New-Object byte[] 32
            [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
            Set-Content -LiteralPath $tokenPath -Value (-join ($bytes | ForEach-Object { $_.ToString('x2') })) -NoNewline -Encoding ASCII
        }
        $env:OPENPROJECT_MCP_LOCAL_TOKEN = (Get-Content -LiteralPath $tokenPath -Raw).Trim()
        $env:OPENPROJECT_MCP_PORT = "$Port"
        $env:OPENPROJECT_MCP_LOG = $logPath
        # Sin redirecciones, Start-Process usa ShellExecute: node hereda el entorno (y lo borra al arrancar)
        # pero no los handles de esta consola, así que quien lanzó esto no queda esperando a node.
        Start-Process -FilePath 'node' -ArgumentList @("`"$(Join-Path $PSScriptRoot 'server.mjs')`"", '--http') -WindowStyle Hidden
        $deadline = (Get-Date).AddSeconds(10)
        while (-not (Test-Listening $Port)) {
            if ((Get-Date) -gt $deadline) { throw "El servidor HTTP no respondió en el puerto $Port. Revisa $logPath." }
            Start-Sleep -Milliseconds 200
        }
        $result = 0
    }
    else { & node (Join-Path $PSScriptRoot 'server.mjs'); $result = $LASTEXITCODE }
} catch {
    [Console]::Error.WriteLine("No se pudo iniciar OpenProject MCP: $($_.Exception.Message)")
    $result = 1
} finally {
    Remove-Item Env:OPENPROJECT_API_KEY -ErrorAction SilentlyContinue
    Remove-Item Env:OPENPROJECT_URL -ErrorAction SilentlyContinue
    Remove-Item Env:OPENPROJECT_MCP_LOCAL_TOKEN -ErrorAction SilentlyContinue
    Remove-Item Env:OPENPROJECT_MCP_PORT -ErrorAction SilentlyContinue
    Remove-Item Env:OPENPROJECT_MCP_LOG -ErrorAction SilentlyContinue
}
exit $result
