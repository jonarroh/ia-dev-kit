# Consolida los reportes de la encuesta de uso de IA (uso-ia-reporte*.json) en un CSV y un resumen.

#

#   powershell -ExecutionPolicy Bypass -File .\tools\encuesta\consolidar.ps1 -Carpeta .\reportes

#

# Cada fila del CSV es una persona (sin nombre: se usa el nombre del archivo como identificador).

# El resumen muestra la distribución de niveles, la metodología principal, los usos promedio y las

# fricciones más repetidas.

param(

    [Parameter(Mandatory = $true)][string]$Carpeta,

    [string]$Salida = (Join-Path $Carpeta 'consolidado.csv')

)

$ErrorActionPreference = 'Stop'

$files = Get-ChildItem -LiteralPath $Carpeta -Filter '*.json' -File

if (-not $files) { throw "No hay archivos .json en $Carpeta" }



$usosKeys = 'implementar', 'depurar', 'revisar-codigo', 'pruebas', 'documentar', 'requisitos-analisis',

    'arquitectura', 'infraestructura-devops', 'datos-sql', 'investigar-aprender', 'gestion-tareas', 'otro'

$rows = @(); $modelRows = @(); $fricciones = @{}; $invalidos = @()

foreach ($f in $files) {

    try { $r = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json }

    catch { $invalidos += $f.Name; continue }

    if ($r.version -ne 1) { $invalidos += $f.Name; continue }

    $row = [ordered]@{

        id               = $f.BaseName

        fecha            = $r.fecha

        rol              = $r.rol

        plan             = $r.plan

        deseo_ia         = $r.deseo_ia

        nivel            = $r.nivel_adopcion.nivel

        herramientas     = (@($r.herramientas | ForEach-Object { $_.nombre }) -join ' ')

        sesiones         = (@($r.herramientas | ForEach-Object { [int]$_.sesiones }) | Measure-Object -Sum).Sum

        dias_activos     = (@($r.herramientas | ForEach-Object { [int]$_.dias_activos }) | Measure-Object -Maximum).Maximum

        metodologia      = $r.metodologia.principal

        revision_indep   = $r.metodologia.revision_independiente

        escribe_pruebas  = $r.metodologia.escribe_pruebas

        modo_permisos    = $r.autonomia.modo_habitual

        skills           = $r.personalizacion.skills

        agentes          = $r.personalizacion.agentes

        hooks            = $r.personalizacion.hooks

        mcp              = (@($r.personalizacion.mcp) -join ' ')

    }

    foreach ($k in $usosKeys) { $row["uso_$k"] = $r.usos_porcentaje.$k }

    $lim = @($r.fricciones | Where-Object { [string]$_ -match '^\s*l[ií]mite de uso' }) | Select-Object -First 1

    $row['limite_uso'] = if ($lim -and [string]$lim -match '(\d+)\s*(veces|vez)') { [int]$Matches[1] } elseif ($lim) { 1 } else { 0 }

    $row['modelo_corto'] = if ($r.modelo_corto.hay_evidencia) { $r.modelo_corto.modelo } else { '' }

    $rows += [pscustomobject]$row

    foreach ($m in @($r.modelos)) {

        if (-not $m.modelo) { continue }

        $modelRows += [pscustomobject]@{

            id = $f.BaseName; modelo = $m.modelo; herramienta = $m.herramienta

            porcentaje = [double]$m.porcentaje_respuestas; sesiones = [int]$m.sesiones

            escalados = [int]$m.escalados; correcciones = [double]$m.correcciones_por_sesion; corr100 = [double]$m.correcciones_por_100_mensajes

            ciclos = [int]$m.ciclos_de_error; abandonos = [int]$m.sesiones_abandonadas

        }

    }

    foreach ($fr in @($r.fricciones)) {

        # Se agrupa por la categoría (lo que va antes de ":"); sin ":", por el texto sin cifras.

        $t = [string]$fr

        $key = if ($t -match '^\s*([^:]{2,60}):') { $Matches[1] } else { $t -replace '\(.*?\)', '' -replace '\d+([.,]\d+)?', '' }

        $key = ($key -replace '\s+', ' ').Trim().ToLowerInvariant()

        if ($key) { $fricciones[$key] = 1 + [int]$fricciones[$key] }

    }

}

$rows | Export-Csv -LiteralPath $Salida -NoTypeInformation -Encoding UTF8

Write-Host "Reportes válidos: $($rows.Count). CSV: $Salida"

if ($invalidos) { Write-Warning "Ignorados (formato inválido): $($invalidos -join ', ')" }



Write-Host "`nNivel de adopción"

$rows | Group-Object nivel | Sort-Object { [int]$_.Name } | ForEach-Object { '  {0}: {1}' -f $_.Name, $_.Count }

Write-Host "`nMetodología principal"

$rows | Group-Object metodologia | Sort-Object Count -Descending | ForEach-Object { '  {0}: {1}' -f $_.Name, $_.Count }

Write-Host "`nUsos promedio (%)"

foreach ($k in $usosKeys) {

    $avg = ($rows | ForEach-Object { [double]$_."uso_$k" } | Measure-Object -Average).Average

    if ($avg -gt 0) { '  {0,-24} {1,5:N1}' -f $k, $avg }

}

if ($modelRows) {

    $modelCsv = [IO.Path]::ChangeExtension($Salida, $null).TrimEnd('.') + '-modelos.csv'

    $modelRows | Export-Csv -LiteralPath $modelCsv -NoTypeInformation -Encoding UTF8

    Write-Host "`nModelos (personas que lo usan · sesiones · correcciones por 100 mensajes promedio · escalados · ciclos · abandonos)"

    $modelRows | Group-Object modelo | Sort-Object { ($_.Group | Measure-Object sesiones -Sum).Sum } -Descending | ForEach-Object {

        $g = $_.Group

        '  {0,-26} {1,3} · {2,5} · {3,5:N2} · {4,4} · {5,4} · {6,4}' -f $_.Name, $g.Count,

            ($g | Measure-Object sesiones -Sum).Sum, ($g | Measure-Object corr100 -Average).Average,

            ($g | Measure-Object escalados -Sum).Sum, ($g | Measure-Object ciclos -Sum).Sum, ($g | Measure-Object abandonos -Sum).Sum

    }

    $cortos = $rows | Where-Object { $_.modelo_corto } | Group-Object modelo_corto

    if ($cortos) {

        Write-Host "`nModelo señalado como corto (personas)"

        $cortos | Sort-Object Count -Descending | ForEach-Object { '  {0}: {1}' -f $_.Name, $_.Count }

    }

    Write-Host "Detalle por persona y modelo: $modelCsv"

}



Write-Host "`nLímite de uso alcanzado, por plan"

$rows | Group-Object plan | ForEach-Object {

    $n = @($_.Group | Where-Object { $_.limite_uso -gt 0 }).Count

    '  {0,-20} {1} de {2} personas lo alcanzaron' -f $(if ($_.Name) { $_.Name } else { '(sin dato)' }), $n, $_.Count

}

Write-Host "`nQué les gustaría hacer con IA"

$rows | Where-Object { $_.deseo_ia } | ForEach-Object { '  - ' + $_.deseo_ia }



Write-Host "`nFricciones más repetidas"

$fricciones.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 10 | ForEach-Object { '  {0}× {1}' -f $_.Value, $_.Key }

