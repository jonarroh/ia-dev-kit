param([Parameter(Mandatory = $true)][string]$Url)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'credentials.ps1')
# Check the crypto path before asking the user for a real credential.
$probe = New-Object Security.SecureString
try {
    foreach ($character in 'openproject-preflight'.ToCharArray()) { $probe.AppendChar($character) }
    if ((Unprotect-OpenProjectToken (Protect-OpenProjectToken $probe)) -ne 'openproject-preflight') { throw 'Fallo la comprobacion de DPAPI.' }
} finally { $probe.Dispose() }
$uri = [uri]$Url
if ($uri.Scheme -ne 'https' -or $uri.AbsolutePath -ne '/' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment) {
    throw 'Usa el origen HTTPS, por ejemplo https://openproject.tu-empresa.com'
}
$configDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'OpenProjectMcp'
New-Item -ItemType Directory -Force -Path $configDir | Out-Null
# Restrict access to the current Windows identity before storing the DPAPI blob.
$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
& icacls.exe $configDir /inheritance:r /grant:r "${identity}:(OI)(CI)F" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'No se pudo proteger la carpeta de configuración.' }
$secret = Read-Host 'Token API de OpenProject (entrada oculta; no lo pegues en el chat)' -AsSecureString
try {
    $encrypted = Protect-OpenProjectToken $secret
    @{ url = $uri.GetLeftPart([System.UriPartial]::Authority); encryption = 'windows-dpapi-utf16-v1'; token = $encrypted } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $configDir 'credentials.json') -Encoding UTF8
} finally { $secret.Dispose() }
Write-Host 'Credencial guardada con DPAPI para este usuario de Windows.'
Write-Host "Para verificar: powershell -NoProfile -File `"$(Join-Path $PSScriptRoot 'launch.ps1')`" -Check"
