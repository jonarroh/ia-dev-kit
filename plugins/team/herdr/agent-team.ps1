# Opens a herdr workspace with one tab per role, each running a named Claude Code agent
# from the `team` plugin (team:analista, team:backend...). Agents talk through `herdr agent prompt <name>`,
# following protocolo.md next to this script.
param(
    [string]$Path = (Get-Location).Path,
    [string]$Prefix,
    [string[]]$Roles = @('analista', 'backend', 'frontend', 'revisor', 'qa')
)
$ErrorActionPreference = 'Stop'

if ($env:HERDR_ENV -ne '1') { throw 'Ejecuta este script desde una pane de herdr.' }
# `pwsh -File` passes "a,b" as one string.
$Roles = @($Roles -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

function Invoke-Herdr {
    $out = & herdr @args 2>&1
    if ($LASTEXITCODE -ne 0) { throw "herdr $($args -join ' ') fallo: $out" }
    ($out -join "`n") | ConvertFrom-Json
}

$root = (Resolve-Path -LiteralPath $Path).Path
if (-not $Prefix) {
    $Prefix = ((Split-Path $root -Leaf).ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
}

# Agent names must be unique per herdr server, so the prefix keeps teams of
# different projects apart.
$names = [ordered]@{}
foreach ($role in $Roles) {
    $name = "$Prefix-$role"
    if ($name -notmatch '^[a-z][a-z0-9_-]{0,31}$') { throw "Nombre de agente invalido: $name (usa -Prefix)." }
    if ($role -notin 'analista', 'backend', 'frontend', 'revisor', 'qa') { throw "Rol desconocido: $role" }
    $names[$role] = $name
}
$live = @((Invoke-Herdr agent list).result.agents | ForEach-Object { $_.name } | Where-Object { $_ })
$taken = @($names.Values | Where-Object { $live -contains $_ })
if ($taken) { throw "Ya hay agentes vivos con esos nombres: $($taken -join ', '). Usa otro -Prefix." }

# Shared board, kept out of git without touching the project's .gitignore.
$board = Join-Path $root '.team'
New-Item -ItemType Directory -Force $board | Out-Null
$exclude = Join-Path $root '.git\info\exclude'
if ((Test-Path -LiteralPath $exclude) -and -not (Select-String -LiteralPath $exclude -Pattern '^/\.team/$' -Quiet)) {
    Add-Content -LiteralPath $exclude '/.team/'
}

$protocol = Join-Path $PSScriptRoot 'protocolo.md'
$roster = ($names.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '

$created = Invoke-Herdr workspace create --cwd $root --label "$Prefix team" --no-focus
$workspaceId = $created.result.workspace.workspace_id
$panes = [ordered]@{}
foreach ($role in $Roles) {
    if ($panes.Count -eq 0) {
        Invoke-Herdr tab rename $created.result.tab.tab_id $role | Out-Null
        $panes[$role] = $created.result.root_pane.pane_id
    } else {
        $tab = Invoke-Herdr tab create --workspace $workspaceId --cwd $root --label $role --no-focus
        $panes[$role] = $tab.result.root_pane.pane_id
    }
}

foreach ($role in $Roles) {
    $name = $names[$role]
    $context = "Modo herdr: no te lanza una sesion principal; corres en tu propia tab y hablas con los demas con herdr agent prompt. Antes de nada lee $protocol. Equipo herdr: $roster. Tu nombre en herdr: $name. Tablero: .team/"
    # A fresh pane may still be loading its shell; agent start needs the prompt.
    $status = $null
    for ($try = 1; ; $try++) {
        try {
            Invoke-Herdr agent start $name --kind claude --pane $panes[$role] --timeout 60000 '--' `
                --agent "team:$role" --name $name --append-system-prompt $context | Out-Null
            break
        } catch {
            # Started but waiting on a dialog (e.g. folder trust): retrying would type into it.
            try { $status = (Invoke-Herdr agent get $name).result.agent.agent_status; break } catch {}
            if ($try -ge 5) { throw }
            Start-Sleep -Seconds 2
        }
    }
    if ($status -eq 'blocked') {
        Write-Host "  $role -> $name ($($panes[$role])) ESPERA RESPUESTA: contesta el dialogo en la tab '$role'"
    } else {
        Write-Host "  $role -> $name ($($panes[$role]))"
    }
}

Invoke-Herdr workspace focus $workspaceId | Out-Null
Write-Host "Equipo '$Prefix' listo en $workspaceId. Habla con el analista en la primera tab."
