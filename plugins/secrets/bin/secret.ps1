<#
  secret: credenciales en el Administrador de credenciales de Windows, capturadas con un diálogo nativo.

  El valor nunca pasa por la línea de comandos, ni por el chat, ni por la salida que ve el agente.

  Uso:
    secret set <nombre>[=Etiqueta] [<nombre2>[=Etiqueta2] ...] [--prompt "texto"] [--force]
                                                     un solo diálogo con un campo por cada credencial
                                                     que falte; se guardan todas o ninguna
    secret has <nombre>                              código 0 si existe, 1 si no
    secret list                                      nombres guardados (sin valores)
    secret remove <nombre>                           borra la credencial
    secret run VAR=nombre [VAR2=nombre2 ...] -- <comando> [args]
                                                     ejecuta el comando con los secretos como
                                                     variables de entorno solo para ese proceso

  Los nombres se guardan como credenciales genéricas con el prefijo "ia-dev-kit:".
  No hay comando "get": leer el valor solo es posible dentro de "run".
#>
# Sin bloque param: los argumentos de "run" se pasan tal cual al comando hijo.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$all = @($args | ForEach-Object { [string]$_ })
$Command = if ($all.Count -gt 0) { $all[0].ToLowerInvariant() } else { 'help' }
$Rest = @(); $Prompt = $null; $Force = $false
if ($all.Count -gt 1) { $tail = $all[1..($all.Count - 1)] } else { $tail = @() }
if ($Command -eq 'run') { $Rest = $tail }
else {
    for ($i = 0; $i -lt $tail.Count; $i++) {
        switch -Regex ($tail[$i]) {
            '^--?prompt$' { $i++; if ($i -lt $tail.Count) { $Prompt = $tail[$i] } }
            '^--?force$' { $Force = $true }
            default { $Rest += $tail[$i] }
        }
    }
}
if ($Command -notin 'set', 'has', 'list', 'remove', 'run', 'help') { [Console]::Error.WriteLine("Comando desconocido: $Command"); exit 1 }
$Prefix = 'ia-dev-kit:'

if (-not $IsWindows -and $PSVersionTable.PSEdition -eq 'Core') {
    [Console]::Error.WriteLine('secret solo funciona en Windows (usa el Administrador de credenciales).')
    exit 1
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Collections.Generic;

public static class IaDevKitCred {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct CREDENTIAL {
        public int Flags; public int Type; public string TargetName; public string Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public int CredentialBlobSize; public IntPtr CredentialBlob; public int Persist;
        public int AttributeCount; public IntPtr Attributes; public string TargetAlias; public string UserName;
    }
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredWriteW(ref CREDENTIAL cred, int flags);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredReadW(string target, int type, int flags, out IntPtr cred);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredDeleteW(string target, int type, int flags);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredEnumerateW(string filter, int flags, out int count, out IntPtr creds);
    [DllImport("advapi32.dll")]
    static extern void CredFree(IntPtr buffer);

    const int GENERIC = 1, PERSIST_LOCAL_MACHINE = 2;

    public static void Write(string target, string user, char[] secret) {
        byte[] blob = Encoding.Unicode.GetBytes(secret);
        IntPtr p = Marshal.AllocHGlobal(blob.Length);
        try {
            Marshal.Copy(blob, 0, p, blob.Length);
            var c = new CREDENTIAL { Type = GENERIC, TargetName = target, UserName = user,
                CredentialBlobSize = blob.Length, CredentialBlob = p, Persist = PERSIST_LOCAL_MACHINE };
            if (!CredWriteW(ref c, 0)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        } finally {
            for (int i = 0; i < blob.Length; i++) Marshal.WriteByte(p, i, 0);
            Marshal.FreeHGlobal(p);
            Array.Clear(blob, 0, blob.Length);
        }
    }
    public static string Read(string target) {
        IntPtr p;
        if (!CredReadW(target, GENERIC, 0, out p)) return null;
        try {
            var c = (CREDENTIAL)Marshal.PtrToStructure(p, typeof(CREDENTIAL));
            return c.CredentialBlobSize == 0 ? "" : Marshal.PtrToStringUni(c.CredentialBlob, c.CredentialBlobSize / 2);
        } finally { CredFree(p); }
    }
    public static bool Exists(string target) {
        IntPtr p;
        if (!CredReadW(target, GENERIC, 0, out p)) return false;
        CredFree(p); return true;
    }
    public static bool Delete(string target) { return CredDeleteW(target, GENERIC, 0); }
    public static string[] List(string prefix) {
        int n; IntPtr arr; var names = new List<string>();
        if (!CredEnumerateW(prefix + "*", 0, out n, out arr)) return names.ToArray();
        try {
            for (int i = 0; i < n; i++) {
                var c = (CREDENTIAL)Marshal.PtrToStructure(Marshal.ReadIntPtr(arr, i * IntPtr.Size), typeof(CREDENTIAL));
                names.Add(c.TargetName.Substring(prefix.Length));
            }
        } finally { CredFree(arr); }
        return names.ToArray();
    }
}
'@

# Escapa un argumento según las reglas de CommandLineToArgvW (las que usan casi todos los programas).
function ConvertTo-WinArg([string]$a) {
    if ($a.Length -gt 0 -and $a -notmatch '[\s"]') { return $a }
    $sb = New-Object System.Text.StringBuilder; [void]$sb.Append('"'); $bs = 0
    foreach ($ch in $a.ToCharArray()) {
        if ($ch -eq '\') { $bs++; continue }
        if ($ch -eq '"') { [void]$sb.Append('\' * ($bs * 2 + 1)); [void]$sb.Append('"') }
        else { if ($bs) { [void]$sb.Append('\' * $bs) }; [void]$sb.Append($ch) }
        $bs = 0
    }
    if ($bs) { [void]$sb.Append('\' * ($bs * 2)) }
    [void]$sb.Append('"'); return $sb.ToString()
}

function Assert-Name([string]$Name) {
    if (-not $Name -or $Name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$') {
        throw "Nombre inválido: usa letras, números, punto, guion o guion bajo (ej. openproject-token)."
    }
}

# Un solo diálogo con un campo enmascarado por credencial. $Items: objetos con Name y Label.
# Devuelve un diccionario nombre -> char[] o $null si se canceló. Guardar exige llenar todos.
function Show-SecretsDialog([object[]]$Items, [string]$Text) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $width = 460; $pad = 16; $inner = $width - 2 * $pad
    $form = New-Object System.Windows.Forms.Form
    $form.Text = if ($Items.Count -eq 1) { 'ia-dev-kit · Credencial' } else { "ia-dev-kit · $($Items.Count) credenciales" }
    $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false
    $form.TopMost = $true; $form.ShowInTaskbar = $true
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $header = New-Object System.Windows.Forms.Label
    $header.Text = $Text; $header.Location = New-Object System.Drawing.Point($pad, 14)
    $header.Size = New-Object System.Drawing.Size($inner, 40)
    $form.Controls.Add($header)

    $y = 60; $boxes = [ordered]@{}
    foreach ($item in $Items) {
        $label = New-Object System.Windows.Forms.Label
        $label.Text = if ($item.Label) { "$($item.Label)  ($($item.Name))" } else { $item.Name }
        $label.Font = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
        $label.Location = New-Object System.Drawing.Point($pad, $y); $label.Size = New-Object System.Drawing.Size($inner, 20)
        $box = New-Object System.Windows.Forms.TextBox
        $box.UseSystemPasswordChar = $true
        $box.Location = New-Object System.Drawing.Point($pad, ($y + 22)); $box.Size = New-Object System.Drawing.Size($inner, 28)
        $form.Controls.AddRange(@($label, $box))
        $boxes[$item.Name] = $box
        $y += 60
    }

    $note = New-Object System.Windows.Forms.Label
    $note.Text = 'Se guardan en el Administrador de credenciales de Windows. El agente no ve los valores.'
    $note.ForeColor = [System.Drawing.Color]::DimGray; $note.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
    $note.Location = New-Object System.Drawing.Point($pad, $y); $note.Size = New-Object System.Drawing.Size($inner, 34)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Guardar'; $ok.DialogResult = 'OK'
    $ok.Location = New-Object System.Drawing.Point(($width - $pad - 184), ($y + 40)); $ok.Size = New-Object System.Drawing.Size(88, 30)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancelar'; $cancel.DialogResult = 'Cancel'
    $cancel.Location = New-Object System.Drawing.Point(($width - $pad - 88), ($y + 40)); $cancel.Size = New-Object System.Drawing.Size(88, 30)
    $form.Controls.AddRange(@($note, $ok, $cancel))
    $form.ClientSize = New-Object System.Drawing.Size($width, ($y + 84))
    $form.AcceptButton = $ok; $form.CancelButton = $cancel

    $first = @($boxes.Values)[0]
    $form.Add_Shown({ $form.Activate(); $first.Focus() })
    # Guardar con algún campo vacío no cierra: se marca el campo y se queda abierto.
    $form.Add_FormClosing({
        param($s, $e)
        if ($form.DialogResult -ne 'OK') { return }
        $empty = @($boxes.Values | Where-Object { $_.TextLength -eq 0 })
        if ($empty) {
            $e.Cancel = $true; $form.DialogResult = 'None'
            $note.Text = 'Llena todos los campos, o cancela para no guardar ninguno.'
            $note.ForeColor = [System.Drawing.Color]::Firebrick
            $empty[0].Focus()
        }
    })
    try {
        if ($form.ShowDialog() -ne 'OK') { return $null }
        $result = [ordered]@{}
        foreach ($k in $boxes.Keys) { $result[$k] = $boxes[$k].Text.ToCharArray() }
        return $result
    } finally {
        foreach ($b in $boxes.Values) { $b.Text = '' }
        $form.Dispose()
    }
}

try {
    switch ($Command) {
        'set' {
            # Uno o varios: nombre o nombre=Etiqueta legible. Un solo diálogo para todos los que falten.
            if (-not $Rest) { throw 'Uso: secret set <nombre>[=Etiqueta] [<nombre2>[=Etiqueta2] ...] [--prompt "texto"] [--force]' }
            $items = @(); $seen = @{}
            foreach ($spec in $Rest) {
                $n, $lbl = $spec -split '=', 2
                Assert-Name $n
                if ($seen[$n]) { continue }; $seen[$n] = $true
                $items += [pscustomobject]@{ Name = $n; Label = $lbl }
            }
            $pending = { @($items | Where-Object { $Force -or -not [IaDevKitCred]::Exists($Prefix + $_.Name) }) }
            $missing = & $pending
            foreach ($it in $items) { if ($missing.Name -notcontains $it.Name) { Write-Output "Ya existe '$($it.Name)'. Usa --force para reemplazarla." } }
            if (-not $missing) { exit 0 }
            # Un solo diálogo a la vez para este usuario: si otro agente ya está pidiendo una
            # credencial, se espera a que termine en vez de abrir una segunda ventana.
            $mutex = New-Object System.Threading.Mutex($false, 'Local\ia-dev-kit-secret-dialog')
            $owned = $false
            try {
                try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
                if (-not $owned) {
                    [Console]::Error.WriteLine('Ya hay un diálogo de credenciales abierto; esperando a que se cierre...')
                    try { $owned = $mutex.WaitOne([TimeSpan]::FromMinutes(10)) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
                    if (-not $owned) { [Console]::Error.WriteLine('Se agotó la espera del otro diálogo.'); exit 4 }
                    # Mientras esperábamos, otra solicitud pudo haber guardado algunas de estas.
                    if (-not $Force) {
                        $missing = & $pending
                        if (-not $missing) { Write-Output 'Ya existen todas (las guardó otra solicitud).'; exit 0 }
                    }
                }
                $text = if ($Prompt) { $Prompt }
                        elseif ($missing.Count -eq 1) { "Escribe el valor de '$($missing[0].Name)'. No lo pegues en el chat." }
                        else { "Escribe los valores de estas $($missing.Count) credenciales. No los pegues en el chat." }
                $values = Show-SecretsDialog $missing $text
                if (-not $values) { [Console]::Error.WriteLine('Cancelado: no se guardó nada.'); exit 3 }
                # Todas o ninguna: si una escritura falla, se deshacen las de esta llamada que eran nuevas.
                $written = @()
                try {
                    foreach ($n in $values.Keys) {
                        $existed = [IaDevKitCred]::Exists($Prefix + $n)
                        [IaDevKitCred]::Write($Prefix + $n, $env:USERNAME, $values[$n])
                        if (-not $existed) { $written += $n }
                    }
                } catch {
                    foreach ($n in $written) { [void][IaDevKitCred]::Delete($Prefix + $n) }
                    throw "No se pudo guardar; no quedó ninguna credencial nueva. $($_.Exception.Message)"
                } finally {
                    foreach ($c in $values.Values) { [Array]::Clear($c, 0, $c.Length) }
                }
                foreach ($n in $values.Keys) { Write-Output "Guardada '$n' en el Administrador de credenciales." }
            } finally {
                if ($owned) { $mutex.ReleaseMutex() }
                $mutex.Dispose()
            }
        }
        'has' {
            $name = $Rest | Select-Object -First 1; Assert-Name $name
            if ([IaDevKitCred]::Exists($Prefix + $name)) { Write-Output 'sí'; exit 0 } else { Write-Output 'no'; exit 1 }
        }
        'list' { [IaDevKitCred]::List($Prefix) | Sort-Object }
        'remove' {
            $name = $Rest | Select-Object -First 1; Assert-Name $name
            if ([IaDevKitCred]::Delete($Prefix + $name)) { Write-Output "Borrada '$name'." } else { Write-Output "No existía '$name'."; exit 1 }
        }
        'run' {
            $sep = [Array]::IndexOf($Rest, '--')
            if ($sep -lt 1 -or $sep -eq $Rest.Count - 1) { throw 'Uso: secret run VAR=nombre [...] -- <comando> [args]' }
            $maps = $Rest[0..($sep - 1)]
            $cmd = $Rest[($sep + 1)..($Rest.Count - 1)]
            $set = @()
            try {
                foreach ($m in $maps) {
                    if ($m -notmatch '^([A-Za-z_][A-Za-z0-9_]*)=(.+)$') { throw "Asignación inválida: $m (usa VAR=nombre)" }
                    $var = $Matches[1]; $name = $Matches[2]; Assert-Name $name
                    $value = [IaDevKitCred]::Read($Prefix + $name)
                    if ($null -eq $value) { throw "No existe la credencial '$name'. Guárdala con: secret set $name" }
                    Set-Item -Path "Env:$var" -Value $value; $set += $var
                }
                $exe = $cmd[0]
                $resolved = Get-Command $exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $resolved) { throw "No se encontró el comando: $exe" }
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $resolved.Source
                $psi.UseShellExecute = $false
                $rest2 = @(); if ($cmd.Count -gt 1) { $rest2 = $cmd[1..($cmd.Count - 1)] }
                $psi.Arguments = (@($rest2 | ForEach-Object { ConvertTo-WinArg $_ }) -join ' ')
                $proc = [System.Diagnostics.Process]::Start($psi)
                $proc.WaitForExit()
                $code = $proc.ExitCode
            } finally { foreach ($v in $set) { Remove-Item -Path "Env:$v" -ErrorAction SilentlyContinue } }
            exit $code
        }
        default { Get-Help $PSCommandPath -Full | Out-String | Write-Output }
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
