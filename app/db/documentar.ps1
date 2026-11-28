# Genera la documentacion de la base de datos a partir del esquema SQL:
#   - diccionario de datos en Markdown
#   - diagrama entidad-relacion en Mermaid
#   - diagrama de clases en Mermaid
#
# Uso:
#   pwsh -NoProfile -File app/db/documentar.ps1

param(
    [string]$Esquema = 'app/db/esquema.sql',
    [string]$SalidaDir = 'doc/db'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Esquema)) { throw "No existe el esquema: $Esquema" }
if (-not (Test-Path $SalidaDir)) { New-Item -ItemType Directory -Path $SalidaDir -Force | Out-Null }

$sql = Get-Content -LiteralPath $Esquema -Raw

# ------------------------------------------------------------------ Analisis

# Extrae cada CREATE TABLE con sus columnas.
$tablas = @()
foreach ($m in [regex]::Matches($sql, '(?is)CREATE TABLE\s+(?:IF NOT EXISTS\s+)?(?:dbo\.)?(\w+)\s*\((.*?)\n\);')) {
    $nombre = $m.Groups[1].Value
    $cuerpo = $m.Groups[2].Value
    $columnas = @()
    foreach ($linea in ($cuerpo -split "`n")) {
        $l = $linea.Trim().TrimEnd(',')
        if (-not $l) { continue }
        if ($l -match '^(CONSTRAINT|PRIMARY KEY|FOREIGN KEY|UNIQUE|CHECK)\b') { continue }
        # nombre  tipo  [resto]
        if ($l -match '^(\w+)\s+([A-Za-z0-9_]+(?:\(\d+(?:,\d+)?\))?)\s*(.*)$') {
            $col = $matches[1]
            $tipo = $matches[2]
            $resto = $matches[3]
            $pk = $resto -match 'PRIMARY KEY'
            $nullable = -not $pk -and $resto -notmatch 'NOT NULL'
            $def = ''
            if ($resto -match 'DEFAULT\s+([^\s,]+)') { $def = $matches[1] }
            $columnas += [pscustomobject]@{
                Nombre   = $col
                Tipo     = $tipo
                EsPK     = $pk
                Nulable  = $nullable
                Default  = $def
            }
        }
    }
    # Claves foraneas declaradas con CONSTRAINT ... FOREIGN KEY
    $fks = @()
    foreach ($f in [regex]::Matches($cuerpo, 'FOREIGN KEY\s*\(([\w,\s]+)\)\s*REFERENCES\s+(?:dbo\.)?(\w+)\s*\(([\w,\s]+)\)')) {
        $origen=@($f.Groups[1].Value -split ',' | ForEach-Object { $_.Trim() })
        $destino=@($f.Groups[3].Value -split ',' | ForEach-Object { $_.Trim() })
        if ($origen.Count -ne $destino.Count) { throw 'Clave compuesta incoherente.' }
        for ($i=0; $i -lt $origen.Count; $i++) {
            $fks += [pscustomobject]@{ Columna=$origen[$i]; TablaRef=$f.Groups[2].Value; ColumnaRef=$destino[$i] }
        }
    }
    $tablas += [pscustomobject]@{
        Nombre   = $nombre
        Columnas = $columnas
        Fks      = $fks
    }
}

# Descripcion de cada tabla, tomada de los comentarios del esquema.
$descripciones = @{}
foreach ($m in [regex]::Matches($sql, '(?m)((?:^[ \t]*--[^\r\n]*\r?\n)+)^CREATE TABLE\s+(?:IF NOT EXISTS\s+)?(?:dbo\.)?(\w+)')) {
    $texto = (($m.Groups[1].Value -split '\r?\n' | ForEach-Object { $_ -replace '^\s*--\s?', '' }) -join ' ').Trim()
    $tabla = $m.Groups[2].Value
    if ($texto -and -not $texto.StartsWith('-')) { $descripciones[$tabla] = $texto }
}

Write-Host "Tablas detectadas: $($tablas.Count)"
foreach ($t in $tablas) { Write-Host "  $($t.Nombre): $($t.Columnas.Count) columnas, $($t.Fks.Count) claves foraneas" }

# ------------------------------------------------------------------ Diccionario

$dic = New-Object System.Collections.ArrayList
$null = $dic.Add('# Diccionario de datos')
$null = $dic.Add('')
$null = $dic.Add('Generado automaticamente desde `app/db/esquema.sql` con `app/db/documentar.ps1`.')
$null = $dic.Add('')
$null = $dic.Add("Tablas: **$($tablas.Count)**")
$null = $dic.Add('')
$null = $dic.Add('## Resumen de tablas')
$null = $dic.Add('')
$null = $dic.Add('| Tabla | Columnas | Claves foraneas | Descripcion |')
$null = $dic.Add('| :- | :-: | :-: | :- |')
foreach ($t in $tablas) {
    $d = if ($descripciones.ContainsKey($t.Nombre)) { $descripciones[$t.Nombre] } else { '' }
    $null = $dic.Add("| ``$($t.Nombre)`` | $($t.Columnas.Count) | $($t.Fks.Count) | $d |")
}
$null = $dic.Add('')

foreach ($t in $tablas) {
    $null = $dic.Add("## Tabla ``$($t.Nombre)``")
    $null = $dic.Add('')
    if ($descripciones.ContainsKey($t.Nombre)) {
        $null = $dic.Add($descripciones[$t.Nombre])
        $null = $dic.Add('')
    }
    $null = $dic.Add('| Columna | Tipo | Clave | Nulable | Por omision |')
    $null = $dic.Add('| :- | :- | :-: | :-: | :- |')
    foreach ($c in $t.Columnas) {
        $clave = if ($c.EsPK) { 'PK' } elseif ($t.Fks | Where-Object { $_.Columna -eq $c.Nombre }) { 'FK' } else { '' }
        $nul = if ($c.Nulable) { 'Si' } else { 'No' }
        $def = if ($c.Default) { "``$($c.Default)``" } else { '' }
        $null = $dic.Add("| ``$($c.Nombre)`` | $($c.Tipo) | $clave | $nul | $def |")
    }
    $null = $dic.Add('')
    if ($t.Fks.Count -gt 0) {
        $null = $dic.Add('**Referencias:**')
        $null = $dic.Add('')
        foreach ($f in $t.Fks) {
            $null = $dic.Add("- ``$($f.Columna)`` -> ``$($f.TablaRef).$($f.ColumnaRef)``")
        }
        $null = $dic.Add('')
    }
}

Set-Content -LiteralPath (Join-Path $SalidaDir 'diccionario-de-datos.md') -Value ($dic -join "`n") -Encoding UTF8
Write-Host "  escrito: $SalidaDir/diccionario-de-datos.md"

# ------------------------------------------------------------------ ER (Mermaid)

$er = New-Object System.Collections.ArrayList
$null = $er.Add('```mermaid')
$null = $er.Add('erDiagram')
foreach ($t in $tablas) {
    $null = $er.Add("    $($t.Nombre.ToUpper()) {")
    foreach ($c in $t.Columnas) {
        $tipo = ($c.Tipo -replace '\(.*\)', '').ToLower()
        $marca = if ($c.EsPK) { ' PK' } else { '' }
        $null = $er.Add("        $tipo $($c.Nombre)$marca")
    }
    $null = $er.Add('    }')
}
foreach ($t in $tablas) {
    foreach ($f in $t.Fks) {
        $null = $er.Add("    $($f.TablaRef.ToUpper()) ||--o{ $($t.Nombre.ToUpper()) : `"$($f.Columna)`"")
    }
}
$null = $er.Add('```')

Set-Content -LiteralPath (Join-Path $SalidaDir 'entidad-relacion.mmd') -Value ($er -join "`n") -Encoding UTF8
Write-Host "  escrito: $SalidaDir/entidad-relacion.mmd"

# ------------------------------------------------------------------ Clases (Mermaid)

$cl = New-Object System.Collections.ArrayList
$null = $cl.Add('```mermaid')
$null = $cl.Add('classDiagram')
foreach ($t in $tablas) {
    $clase = (Get-Culture).TextInfo.ToTitleCase($t.Nombre) -replace '_', ''
    $null = $cl.Add("    class $clase {")
    foreach ($c in $t.Columnas) {
        $vis = if ($c.EsPK) { '+' } else { '-' }
        $tipo = $c.Tipo -replace '\s', ''
        $null = $cl.Add("        $vis$tipo $($c.Nombre)")
    }
    $null = $cl.Add('    }')
}
foreach ($t in $tablas) {
    $origen = (Get-Culture).TextInfo.ToTitleCase($t.Nombre) -replace '_', ''
    foreach ($f in $t.Fks) {
        $destino = (Get-Culture).TextInfo.ToTitleCase($f.TablaRef) -replace '_', ''
        $null = $cl.Add("    $destino `"1`" --> `"*`" $origen : $($f.Columna)")
    }
}
$null = $cl.Add('```')

Set-Content -LiteralPath (Join-Path $SalidaDir 'clases.mmd') -Value ($cl -join "`n") -Encoding UTF8
Write-Host "  escrito: $SalidaDir/clases.mmd"

Write-Host ''
Write-Host 'Documentacion de la base de datos generada.' -ForegroundColor Green
ConvertTo-Json -InputObject @($tablas) -Depth 8 | Set-Content -LiteralPath (Join-Path $SalidaDir 'esquema.json') -Encoding UTF8
