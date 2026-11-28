# DespliegaUML - Analizador de estructura y despliegue de proyectos.
#
# Se ejecuta desde la carpeta del proyecto y abre una ventana con los dos
# diagramas: el de componentes y el de despliegue.
#
#   .\app\DespliegaUML.ps1 -Ruta C:\proyecto
#   .\DespliegaUML.ps1
#   .\DespliegaUML.ps1 -Ruta C:\otro\proyecto
#   .\DespliegaUML.ps1 -Url https://github.com/usuario/repositorio
#
# Requiere Windows con PowerShell 5.1 o superior (incluido en Windows 10 y 11).

[CmdletBinding()]
param(
    [string]$Ruta,
    [string]$Url,
    # Nombre con el que se etiqueta el proyecto. Si se omite, se deduce del
    # manifiesto o del nombre de la carpeta.
    [string]$Nombre,
    # Analisis en texto, sin ventana.
    [switch]$Consola,
    # Menu interactivo en la consola.
    [switch]$Menu,
    [ValidateSet('md', 'mermaid', 'mermaid-despliegue', 'json', 'json-ext')]
    [string]$Exportar,
    [string]$Salida,
    [string]$Historial,
    [switch]$SinHistorial
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- dependencias
# Solo se cargan modulos de la copia local revisada.



function Get-RutaModulos {
    if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'lib/Analizador.ps1'))) {
        return (Join-Path $PSScriptRoot 'lib')
    }
    throw 'Faltan modulos locales. Descargue y verifique el paquete completo antes de ejecutar.'
}

$script:DirLib = Get-RutaModulos
. (Join-Path $script:DirLib 'Analizador.ps1')
. (Join-Path $script:DirLib 'Despliegue.ps1')
. (Join-Path $script:DirLib 'Layout.ps1')
. (Join-Path $script:DirLib 'Dibujo.ps1')
. (Join-Path $script:DirLib 'Diagramas.ps1')
. (Join-Path $script:DirLib 'Persistencia.ps1')

function Invoke-ClonarRepositorio {
    param([string]$Direccion)
    $temporal = Join-Path ([System.IO.Path]::GetTempPath()) ("despliegauml-repo-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    Write-Host "  Descargando $Direccion ..." -ForegroundColor DarkGray
    # git escribe el progreso en stderr. Con $ErrorActionPreference='Stop', un
    # '2>&1' convierte ese stderr en error terminante y aborta la clonacion
    # aunque el clon haya funcionado. Por eso se aisla: se baja a 'Continue'
    # dentro del bloque y se decide por el codigo de salida y por el disco.
    $previo = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & git clone --depth 1 $Direccion $temporal 2>&1 | Out-Null
        $codigo = $LASTEXITCODE
    } catch {
        $codigo = -1
    } finally {
        $ErrorActionPreference = $previo
    }
    if ($codigo -eq 0 -and (Test-Path (Join-Path $temporal '.git'))) {
        $nombre = ($Direccion.TrimEnd('/') -split '/')[-1] -replace '\.git$', ''
        return [pscustomobject]@{ Ruta = $temporal; Nombre = $nombre }
    }
    Write-Host "  No se pudo descargar el repositorio (git devolvio $codigo)." -ForegroundColor Red
    Write-Host '  Hace falta git instalado y en el PATH, y acceso al repositorio.' -ForegroundColor DarkGray
    if (Test-Path $temporal) { Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue }
    return $null
}

function Show-MenuConsola {
    while ($true) {
        Write-Host ''
        Write-Host '  DespliegaUML' -ForegroundColor Cyan
        Write-Host '    1. Analizar la carpeta actual' -ForegroundColor Gray
        Write-Host '    2. Analizar otra ruta' -ForegroundColor Gray
        Write-Host '    3. Analizar un repositorio de GitHub' -ForegroundColor Gray
        Write-Host '    4. Salir' -ForegroundColor Gray
        $op = Read-Host '  Opcion'
        switch ($op) {
            '1' { return (Get-Location).Path }
            '2' { return (Read-Host '  Ruta del proyecto') }
            '3' { return (Read-Host '  URL del repositorio') }
            '4' { return $null }
            default { Write-Host '  Opcion no valida.' -ForegroundColor DarkYellow }
        }
    }
}

# ---------------------------------------------------------------- principal
Write-Host ''
Write-Host '  DespliegaUML' -ForegroundColor Cyan -NoNewline
Write-Host '  -  diagramas de componentes y despliegue' -ForegroundColor DarkGray
Write-Host ''

$rutaProyecto = $Ruta
$nombreProyecto = $Nombre
$clonado = $null

if ($Url) {
    $clonado = Invoke-ClonarRepositorio -Direccion $Url
    if (-not $clonado) { return }
    $rutaProyecto = $clonado.Ruta
    $nombreProyecto = $clonado.Nombre
}

if (-not $rutaProyecto) {
    if ($Menu) {
        $rutaProyecto = Show-MenuConsola
        if (-not $rutaProyecto) { return }
    } else {
        # Caso principal: se abre PowerShell dentro de la carpeta del proyecto.
        # Vale tanto para la ventana como para -Consola.
        $rutaProyecto = (Get-Location).Path
    }
}

# La ventana aparece antes de analizar. Su runspace mantiene el hilo grafico libre.
if (-not $Exportar -and -not $Consola) {
    $form=$null
    $uiFinalizada=$false
    try {
        . (Join-Path $script:DirLib 'Ventana.ps1')
        $form=New-FormularioPrincipal -RutaInicial $rutaProyecto -NombreProyecto $nombreProyecto -Historial $Historial -SinHistorial:$SinHistorial
        $form.WindowState=[System.Windows.Forms.FormWindowState]::Maximized
        [void]$form.ShowDialog()
        $uiFinalizada=$true
        return
    } catch {
        Write-Host "  No se pudo abrir la ventana: $_" -ForegroundColor Red
        Write-Host '  Se muestra el analisis en la consola.' -ForegroundColor DarkGray
        $Consola=$true
    } finally {
        if($form){$form.Dispose()}
        if($uiFinalizada -and $clonado){Remove-Item -LiteralPath $clonado.Ruta -Recurse -Force -ErrorAction SilentlyContinue}
    }
}

Write-Host "  Analizando: $rutaProyecto" -ForegroundColor DarkGray
$cronometro = [System.Diagnostics.Stopwatch]::StartNew()
$opciones=@{ Ruta=$rutaProyecto; NombreSugerido=$nombreProyecto; SinHistorial=$SinHistorial }
if ($Historial) { $opciones.BaseDatos=$Historial }
$ejecucion = Invoke-AnalisisRegistrado @opciones
$modelo = $ejecucion.Modelo
$despliegue = $ejecucion.Despliegue
$cronometro.Stop()
Write-Host ("  Listo en {0} ms  -  {1} componentes, {2} nodos" -f `
    $cronometro.ElapsedMilliseconds, $modelo.Componentes.Count, $despliegue.Nodos.Count) -ForegroundColor DarkGray

$nombreArchivo = ([regex]::Replace($modelo.Nombre, '[^\p{L}\p{Nd}._-]', '_')).Trim('.')
if (-not $nombreArchivo) { $nombreArchivo = 'proyecto' }

# Exportaciones sin ventana.
if ($Exportar) {
    # Si el destino apunta a una carpeta que no existe, se crea; si no, el
    # usuario recibe un error crudo de Set-Content en lugar de su informe.
    if ($Salida) {
        $dirSalida = Split-Path -Parent $Salida
        if ($dirSalida -and -not (Test-Path -LiteralPath $dirSalida)) {
            New-Item -ItemType Directory -Path $dirSalida -Force | Out-Null
        }
    }
    switch ($Exportar) {
        'md' {
            if (-not $Salida) { $Salida = Join-Path (Get-Location) "$nombreArchivo-informe.md" }
            Set-Content -LiteralPath $Salida -Value (Write-InformeTexto -Modelo $modelo -Despliegue $despliegue) -Encoding UTF8
            Write-Host "  Informe escrito en: $Salida" -ForegroundColor Green
        }
        'mermaid' {
            if (-not $Salida) { $Salida = Join-Path (Get-Location) "$nombreArchivo-componentes.mmd" }
            Set-Content -LiteralPath $Salida -Value (Export-DiagramaMermaid -Modelo $modelo) -Encoding UTF8
            Write-Host "  Diagrama Mermaid escrito en: $Salida" -ForegroundColor Green
        }
        'mermaid-despliegue' {
            if (-not $Salida) { $Salida = Join-Path (Get-Location) "$nombreArchivo-despliegue.mmd" }
            Set-Content -LiteralPath $Salida -Value (Export-DespliegueMermaid -Despliegue $despliegue) -Encoding UTF8
            Write-Host "  Diagrama de despliegue Mermaid escrito en: $Salida" -ForegroundColor Green
        }
        'json' {
            if (-not $Salida) { $Salida = Join-Path (Get-Location) "$nombreArchivo-modelo.json" }
            $modelo | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Salida -Encoding UTF8
            Write-Host "  Modelo JSON escrito en: $Salida" -ForegroundColor Green
        }
        'json-ext' {
            # Contrato estable para la extension de VS Code: sin rutas absolutas.
            if (-not $Salida) { $Salida = Join-Path (Get-Location) "$nombreArchivo-extension.json" }
            $componentes = @($modelo.Componentes | ForEach-Object {
                [pscustomobject]@{
                    Id = $_.Id; Nombre = $_.Nombre; Estereotipo = $_.Estereotipo
                    Lenguaje = $_.Lenguaje; Archivos = $_.Archivos; Lineas = $_.Lineas
                }
            })
            $nodos = @($despliegue.Nodos | ForEach-Object {
                [pscustomobject]@{
                    Id = $_.Id; Nombre = $_.Nombre; Tipo = $_.Tipo
                    So = $_.So; Cpu = $_.Cpu; Memoria = $_.Memoria
                    Artefactos = @($_.Artefactos); Puertos = @($_.Puertos); Detalle = $_.Detalle
                }
            })
            $contrato = [pscustomobject]@{
                contrato     = 'despliegauml/1'
                generado_utc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
                proyecto     = $modelo.Nombre
                metricas     = [pscustomobject]@{
                    componentes = @($modelo.Componentes).Count
                    dependencias = @($modelo.Dependencias).Count
                    ciclos = @($modelo.Ciclos).Count
                    nodos = @($despliegue.Nodos).Count
                    archivos = $modelo.TotalArchivos
                    lineas = $modelo.TotalLineas
                }
                componentes  = $componentes
                dependencias = @($modelo.Dependencias)
                externas     = @($modelo.Externas)
                ciclos       = @($modelo.Ciclos)
                niveles      = $modelo.Niveles
                despliegue   = [pscustomobject]@{
                    nodos = $nodos
                    pipelines = @($despliegue.Pipelines)
                    destinos = @($despliegue.Destinos)
                    artefactos = @($despliegue.Artefactos)
                }
            }
            $contrato | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Salida -Encoding UTF8
            Write-Host "  Contrato de extension escrito en: $Salida" -ForegroundColor Green
        }
    }
    if ($clonado) { Remove-Item -LiteralPath $clonado.Ruta -Recurse -Force -ErrorAction SilentlyContinue }
    return
}

# Modo consola explicito.
if ($Consola) {
    Write-DiagramaComponentes -Modelo $modelo
    Write-DiagramaDespliegue -Modelo $modelo -Despliegue $despliegue
    Write-DependenciasExternas -Modelo $modelo
    if ($clonado) { Remove-Item -LiteralPath $clonado.Ruta -Recurse -Force -ErrorAction SilentlyContinue }
    return
}

# ---------------------------------------------------------------- ventana
$layoutComponentes = Get-LayoutComponentes -Modelo $modelo
$layoutDespliegue = Get-LayoutDespliegue -Modelo $modelo -Despliegue $despliegue

$form = $null
try {
    . (Join-Path $script:DirLib 'Ventana.ps1')
    $form = New-FormularioPrincipal `
        -Modelo $modelo `
        -Despliegue $despliegue `
        -LayoutComponentes $layoutComponentes `
        -LayoutDespliegue $layoutDespliegue `
        -NombreProyecto $modelo.Nombre
    [void]$form.ShowDialog()
} catch {
    Write-Host ''
    Write-Host "  No se pudo abrir la ventana: $_" -ForegroundColor Red
    Write-Host '  Se muestra el analisis en la consola.' -ForegroundColor DarkGray
    Write-DiagramaComponentes -Modelo $modelo
    Write-DiagramaDespliegue -Modelo $modelo -Despliegue $despliegue
} finally {
    if ($form) { $form.Dispose() }
    if ($clonado) { Remove-Item -LiteralPath $clonado.Ruta -Recurse -Force -ErrorAction SilentlyContinue }
}

