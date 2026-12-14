# DPAPI through .NET: independent of Microsoft.PowerShell.Security module loading.
Add-Type -AssemblyName System.Security -ErrorAction Stop

function Protect-OpenProjectToken {
    param([Parameter(Mandatory = $true)][Security.SecureString]$Secret)
    if ($Secret.Length -eq 0) { throw 'El token esta vacio.' }
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    $bytes = New-Object byte[] ($Secret.Length * 2)
    try {
        [Runtime.InteropServices.Marshal]::Copy($ptr, $bytes, 0, $bytes.Length)
        $encrypted = [Security.Cryptography.ProtectedData]::Protect($bytes, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        return [Convert]::ToBase64String($encrypted)
    } finally {
        [Array]::Clear($bytes, 0, $bytes.Length)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    }
}

function Unprotect-OpenProjectToken {
    param([Parameter(Mandatory = $true)][string]$Encrypted)
    $bytes = [Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($Encrypted), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
    try { return [Text.Encoding]::Unicode.GetString($bytes) }
    finally { [Array]::Clear($bytes, 0, $bytes.Length) }
}
