# Instalador de DespliegaUML.
#
# Deja la orden "despliega" disponible en PowerShell, para abrir la aplicacion
# desde la carpeta de cualquier proyecto escribiendo una sola palabra:
#
#   cd C:\ruta\al\proyecto
#   despliega
#
# Uso:
#   .\app\Instalar.ps1 # copia local revisada
#   .\Instalar.ps1            -> instala
#   .\Instalar.ps1 -Quitar    -> desinstala
#
# No requiere permisos de administrador: escribe en el perfil del usuario.

[CmdletBinding()]
param(
    [switch]$Quitar,
    # Ruta del perfil a modificar. Solo se usa en las pruebas automatizadas,
    # para no tocar el perfil real del usuario.
    [string]$RutaPerfil,
    # Fuerza la descarga del script en lugar de usar la copia local.
    [switch]$Remoto,
    [uri]$PaqueteUri,
    [ValidatePattern('^[A-Fa-f0-9]{64}$')][string]$Sha256
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:BaseRemota = 'https://despliegauml.surge.sh/app'

function Get-RutaScript {
    # Si hay copia local se usa esa; si no (ejecucion remota con irm), se
    # descarga a una carpeta del usuario para que la orden siga funcionando
    # despues de cerrar esta sesion.
    if (-not $Remoto -and $PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'DespliegaUML.ps1'))) {
        return (Join-Path $PSScriptRoot 'DespliegaUML.ps1')
    }
    if (-not $Sha256) { throw 'Falta SHA256 del paquete, obtenido por un canal confiable.' }
    if (-not $PaqueteUri -or $PaqueteUri.Scheme -ne 'https' -or $PaqueteUri.Host -ne 'github.com' -or
        $PaqueteUri.AbsolutePath -notmatch '^/UPT-FAING-EPIS/si784-2026-ii-si784-2026-ii-proyecto-group-1/releases/download/v[^/]+/DespliegaUML-[^/]+\.zip$') {
        throw 'Use un paquete HTTPS de un release versionado del repositorio oficial.'
    }
    $paquetes = Join-Path $env:LOCALAPPDATA 'DespliegaUML/paquetes'
    $dir = Join-Path $paquetes ($Sha256.ToLowerInvariant() + '-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $zip = Join-Path $dir 'paquete.zip'
    Invoke-WebRequest -Uri $PaqueteUri -OutFile $zip -UseBasicParsing
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Sha256) { throw 'SHA256 incorrecto; no se ejecuto ni instalo el paquete.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archivo=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $raiz=[IO.Path]::GetFullPath($dir).TrimEnd('\') + [IO.Path]::DirectorySeparatorChar
        foreach ($e in $archivo.Entries) {
            $ruta=[IO.Path]::GetFullPath((Join-Path $dir $e.FullName))
            if (-not $ruta.StartsWith($raiz,[StringComparison]::OrdinalIgnoreCase)) { throw 'El ZIP contiene una ruta fuera del paquete.' }
        }
    } finally { $archivo.Dispose() }
    [IO.Compression.ZipFile]::ExtractToDirectory($zip,$dir)
    $entrada=Join-Path $dir 'DespliegaUML/DespliegaUML.ps1'
    if (-not (Test-Path -LiteralPath $entrada)) { throw 'El paquete verificado no contiene la aplicacion.' }
    return $entrada
}

# Bloque que se escribe en el perfil. Define la funcion "despliega", que
# reenvia todos los argumentos al script. Se guarda la ruta del script para
# que la orden siga funcionando aunque se cambie de carpeta.
$marcaInicio = '# >>> DespliegaUML >>>'
$marcaFin = '# <<< DespliegaUML <<<'

function Get-BloquePerfil {
    param([string]$RutaDestino)
    $RutaDestino = $RutaDestino.Replace("'", "''")
    return @"
$marcaInicio
# Analiza el proyecto de la carpeta actual y genera sus diagramas de
# componentes y de despliegue. Instalado por Instalar.ps1.
function despliega {
    & '$RutaDestino' @args
}
$marcaFin
"@
}

function Get-RutaPerfil {
    # En PowerShell 5.1 el perfil por defecto no siempre existe.
    if ($PROFILE.CurrentUserAllHosts) { return $PROFILE.CurrentUserAllHosts }
    return $PROFILE
}

$rutaScript = $null
if (-not $Quitar) { $rutaScript = Get-RutaScript }

$rutaPerfil = if ($RutaPerfil) { $RutaPerfil } else { Get-RutaPerfil }
$dirPerfil = Split-Path -Parent $rutaPerfil
if (-not (Test-Path $dirPerfil)) { New-Item -ItemType Directory -Path $dirPerfil -Force | Out-Null }

if ($Quitar) {
    # Quita tambien la funcion de la sesion actual, no solo del perfil futuro.
    Remove-Item -LiteralPath 'Function:\despliega' -ErrorAction SilentlyContinue
    if (-not (Test-Path $rutaPerfil)) {
        Write-Host '  No hay perfil de PowerShell: nada que quitar.' -ForegroundColor DarkYellow
        return
    }
    $contenido = [IO.File]::ReadAllText([IO.Path]::GetFullPath($rutaPerfil))
    $patron = [regex]::Escape($marcaInicio) + '.*?' + [regex]::Escape($marcaFin)
    $nuevo = [regex]::Replace($contenido, $patron, '', 'Singleline')
    [IO.File]::WriteAllText([IO.Path]::GetFullPath($rutaPerfil),($nuevo.TrimEnd() + "`r`n"),(New-Object Text.UTF8Encoding($true)))
    Write-Host '  Orden "despliega" eliminada del perfil.' -ForegroundColor Green
    Write-Host "  Perfil: $rutaPerfil" -ForegroundColor DarkGray
    return
}

if (-not (Test-Path $rutaScript)) {
    Write-Host "  No se encontro DespliegaUML.ps1." -ForegroundColor Red
    Write-Host "  Se esperaba en: $rutaScript" -ForegroundColor DarkGray
    exit 1
}

# Se escribe siempre la ruta actual del script: reinstalar desde otra carpeta
# actualiza la orden en lugar de duplicarla.
$bloque = Get-BloquePerfil -RutaDestino $rutaScript

if (Test-Path $rutaPerfil) {
    $contenido = [IO.File]::ReadAllText([IO.Path]::GetFullPath($rutaPerfil))
    if ($contenido -match [regex]::Escape($marcaInicio)) {
        $patron = [regex]::Escape($marcaInicio) + '.*?' + [regex]::Escape($marcaFin)
        $contenido = [regex]::Replace($contenido, $patron, $bloque, 'Singleline')
    } else {
        $contenido = $contenido.TrimEnd() + "`n`n" + $bloque + "`n"
    }
} else {
    $contenido = $bloque + "`n"
}

[IO.File]::WriteAllText([IO.Path]::GetFullPath($rutaPerfil),$contenido,(New-Object Text.UTF8Encoding($true)))

# Registra tambien la funcion en el ambito global de esta consola. El perfil
# asegura las sesiones futuras; esta funcion permite usar "despliega" sin
# cerrar/reabrir PowerShell despues de ejecutar irm ... | iex, e incluso si el
# instalador se lanzo como archivo mediante &.
$rutaScriptSegura = $rutaScript.Replace("'", "''")
$comandoDespliega = "& '$rutaScriptSegura' @args"
Set-Item -Path 'Function:\global:despliega' -Value ([scriptblock]::Create($comandoDespliega)) -Force

Write-Host ''
Write-Host '  DespliegaUML instalado.' -ForegroundColor Green
Write-Host "  Perfil:  $rutaPerfil" -ForegroundColor DarkGray
Write-Host "  Script:  $rutaScript" -ForegroundColor DarkGray
Write-Host ''
Write-Host '  Como se usa, desde la carpeta de cualquier proyecto:' -ForegroundColor White
Write-Host '      despliega' -ForegroundColor Cyan
Write-Host '      despliega -Exportar md' -ForegroundColor Cyan
Write-Host '      despliega -Consola' -ForegroundColor Cyan
Write-Host ''
Write-Host '  Ya puedes ejecutar "despliega" en esta misma consola.' -ForegroundColor DarkGray
Write-Host '  En futuras consolas, la orden se carga desde el perfil automaticamente.' -ForegroundColor DarkGray
Write-Host ''




