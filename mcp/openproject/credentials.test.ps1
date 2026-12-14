$ErrorActionPreference = 'Stop'
# A broken/unavailable Security module must not prevent credential persistence.
$PSModuleAutoLoadingPreference = 'None'
Import-Module Microsoft.PowerShell.Utility -ErrorAction Stop
. ([IO.Path]::Combine($PSScriptRoot, 'credentials.ps1'))
$secret = New-Object Security.SecureString
try {
    $expected = 'mcp-test-' + [char]0x00e9 + [char]0x4e2d
    foreach ($character in $expected.ToCharArray()) { $secret.AppendChar($character) }
    $encrypted = Protect-OpenProjectToken $secret
    if ($encrypted.Contains($expected)) { throw 'Texto plano en el resultado.' }
    if ((Unprotect-OpenProjectToken $encrypted) -ne $expected) { throw 'Fallo de roundtrip.' }
    $failed = $false
    try { Unprotect-OpenProjectToken 'invalid-base64' | Out-Null } catch { $failed = $true }
    if (-not $failed) { throw 'Se acepto una credencial invalida.' }
    if (Get-Module Microsoft.PowerShell.Security) { throw 'El test cargo el modulo Security.' }
    Write-Output 'DPAPI_TEST_OK (sin Microsoft.PowerShell.Security)'
} finally { $secret.Dispose() }
