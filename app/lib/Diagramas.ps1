# Renderizado de los diagramas en la consola.
# El diagrama de componentes se dibuja por niveles de dependencia;
# el de despliegue, por capas de infraestructura.

Set-StrictMode -Version Latest

function Get-AnchoConsola {
    try {
        $w = $Host.UI.RawUI.WindowSize.Width
        if ($w -ge 60) { return $w }
    } catch { }
    return 100
}

function Write-Titulo {
    param([string]$Texto)
    $ancho = [Math]::Min((Get-AnchoConsola) - 2, 78)
    Write-Host ''
    Write-Host (' ' + ('=' * $ancho)) -ForegroundColor DarkCyan
    Write-Host ('  ' + $Texto) -ForegroundColor Cyan
    Write-Host (' ' + ('=' * $ancho)) -ForegroundColor DarkCyan
}

function Write-Subtitulo {
    param([string]$Texto)
    Write-Host ''
    Write-Host "  $Texto" -ForegroundColor Yellow
    Write-Host ('  ' + ('-' * [Math]::Min((Get-AnchoConsola) - 4, 70))) -ForegroundColor DarkGray
}

function Get-ColorEstereotipo {
    param([string]$Estereotipo)
    switch ($Estereotipo) {
        'service'    { return 'Green' }
        'interface'  { return 'Magenta' }
        'database'   { return 'Blue' }
        'library'    { return 'Cyan' }
        'test'       { return 'DarkYellow' }
        'deployment' { return 'Yellow' }
        default      { return 'White' }
    }
}

function Write-DiagramaComponentes {
    # Dibuja el diagrama de componentes agrupado por nivel de dependencia.
    param([pscustomobject]$Modelo)

    Write-Titulo "DIAGRAMA DE COMPONENTES - $($Modelo.Nombre)"

    if ($Modelo.Componentes.Count -eq 0) {
        Write-Host '  No se encontraron componentes de codigo.' -ForegroundColor DarkYellow
        Write-Host '  El proyecto no contiene archivos de codigo fuente reconocidos' -ForegroundColor DarkGray
        Write-Host '  (solo documentacion, binarios o archivos comprimidos).' -ForegroundColor DarkGray
        Write-Host "  Archivos revisados: $($Modelo.TotalArchivos)" -ForegroundColor DarkGray
        return
    }

    # Agrupar por nivel
    $porNivel = @{}
    foreach ($c in $Modelo.Componentes) {
        $n = 0
        if ($Modelo.Niveles.ContainsKey($c.Id)) { $n = $Modelo.Niveles[$c.Id] }
        if (-not $porNivel.ContainsKey($n)) { $porNivel[$n] = New-Object System.Collections.ArrayList }
        $null = $porNivel[$n].Add($c)
    }

    $niveles = $porNivel.Keys | Sort-Object
    foreach ($n in $niveles) {
        $etiqueta = "Nivel $n"
        if ($n -eq 0) { $etiqueta = 'Nivel 0 (no depende de otros)' }
        Write-Host ''
        Write-Host "  [$etiqueta]" -ForegroundColor DarkGray
        foreach ($c in ($porNivel[$n] | Sort-Object Nombre)) {
            $color = Get-ColorEstereotipo $c.Estereotipo
            $marca = '[-]'
            $linea = "    {0} {1,-28} {2,-12} {3,4} arch {4,7} lineas" -f `
                $marca, $c.Nombre, "($($c.Estereotipo))", $c.Archivos, $c.Lineas
            Write-Host $linea -ForegroundColor $color
        }
    }

    if ($Modelo.Dependencias.Count -gt 0) {
        Write-Subtitulo 'Dependencias entre componentes'
        $nombrePorId = @{}
        foreach ($c in $Modelo.Componentes) { $nombrePorId[$c.Id] = $c.Nombre }
        foreach ($d in ($Modelo.Dependencias | Sort-Object Origen, Destino)) {
            $o = $nombrePorId[$d.Origen]; $dst = $nombrePorId[$d.Destino]
            Write-Host "    $o  -->  $dst" -ForegroundColor Gray
            Write-Host "         ($($d.Detalle))" -ForegroundColor DarkGray
        }
    } else {
        Write-Host ''
        Write-Host '  Sin dependencias internas detectadas entre componentes.' -ForegroundColor DarkGray
    }

    if ($Modelo.Ciclos.Count -gt 0) {
        Write-Subtitulo 'ALERTA: ciclos de dependencia'
        foreach ($ciclo in $Modelo.Ciclos) {
            Write-Host "    ! $ciclo" -ForegroundColor Red
        }
    } else {
        Write-Host ''
        Write-Host '  Sin ciclos de dependencia. El grafo es aciclico.' -ForegroundColor Green
    }

    Write-Subtitulo 'Resumen'
    $porEst = $Modelo.Componentes | Group-Object Estereotipo | Sort-Object Count -Descending
    foreach ($g in $porEst) {
        Write-Host ("    {0,-14} {1}" -f $g.Name, $g.Count) -ForegroundColor Gray
    }
    Write-Host ("    {0,-14} {1}" -f 'Total', "$($Modelo.Componentes.Count) componentes, $($Modelo.TotalArchivos) archivos, $($Modelo.TotalLineas) lineas") -ForegroundColor White
}

function Write-DiagramaDespliegue {
    # Dibuja el diagrama de despliegue en capas de infraestructura.
    param([pscustomobject]$Modelo, [pscustomobject]$Despliegue)

    Write-Titulo "DIAGRAMA DE DESPLIEGUE - $($Modelo.Nombre)"

    Write-Host ''
    Write-Host '  Tecnologias detectadas: ' -NoNewline -ForegroundColor DarkGray
    if ($Modelo.Tipos.Count -gt 0) {
        Write-Host (($Modelo.Tipos) -join ', ') -ForegroundColor White
    } else {
        Write-Host '(no identificadas)' -ForegroundColor DarkGray
    }

    Write-Subtitulo 'Nodos de despliegue'
    $capas = @{
        'device'                = 'Dispositivos'
        'container'             = 'Contenedores'
        'executionEnvironment'  = 'Servidores / entornos de ejecucion'
        'cloudRegion'           = 'Nube'
    }
    foreach ($tipo in @('device', 'container', 'executionEnvironment', 'cloudRegion')) {
        $nodosTipo = $Despliegue.Nodos | Where-Object { $_.Tipo -eq $tipo }
        if (-not $nodosTipo) { continue }
        Write-Host ''
        Write-Host "  [$($capas[$tipo])]" -ForegroundColor DarkGray
        foreach ($n in $nodosTipo) {
            Write-Host "    +-- $($n.Nombre)" -ForegroundColor Cyan
            if ($n.So) { Write-Host "    |     SO / imagen : $($n.So)" -ForegroundColor Gray }
            if ($n.Puertos -and $n.Puertos.Count -gt 0) {
                Write-Host "    |     Puertos     : $(($n.Puertos | Sort-Object -Unique) -join ', ')" -ForegroundColor Gray
            }
            if ($n.Artefactos.Count -gt 0) {
                Write-Host "    |     Artefactos  : $(($n.Artefactos) -join ', ')" -ForegroundColor Gray
            }
            if ($n.Detalle) { Write-Host "    |     $($n.Detalle)" -ForegroundColor DarkGray }
            Write-Host '    |' -ForegroundColor DarkGray
        }
    }

    if ($Despliegue.Artefactos.Count -gt 0) {
        Write-Subtitulo 'Artefactos desplegables'
        foreach ($a in $Despliegue.Artefactos) {
            $comps = if ($a.Componentes.Count -gt 0) { " -> $($a.Componentes -join ', ')" } else { '' }
            Write-Host ("    {0,-24} ({1}){2}" -f $a.Nombre, $a.Tipo, $comps) -ForegroundColor Gray
        }
    }

    Write-Subtitulo 'Publicacion y automatizacion'
    Write-Host '    Destinos:' -ForegroundColor DarkGray
    foreach ($d in $Despliegue.Destinos) {
        Write-Host "      - $($d.Nombre) [$($d.Tipo)]" -ForegroundColor Green
    }
    if ($Despliegue.Pipelines.Count -gt 0) {
        Write-Host '    Pipelines CI/CD:' -ForegroundColor DarkGray
        foreach ($p in $Despliegue.Pipelines) {
            Write-Host "      - $($p.Nombre) ($($p.Plataforma))" -ForegroundColor Green
            if ($p.Etapas.Count -gt 0) {
                Write-Host "        etapas: $(($p.Etapas) -join ' -> ')" -ForegroundColor DarkGray
            }
        }
    } else {
        Write-Host '    Sin pipelines de integracion continua.' -ForegroundColor DarkYellow
    }
    if ($Despliegue.Puertos.Count -gt 0) {
        Write-Host "    Puertos expuestos: $(($Despliegue.Puertos) -join ', ')" -ForegroundColor Gray
    }
}

function Write-DependenciasExternas {
    param([pscustomobject]$Modelo)
    if ($Modelo.Externas.Count -eq 0) { return }
    Write-Subtitulo "Dependencias de terceros ($($Modelo.Externas.Count))"
    $porEco = $Modelo.Externas | Group-Object Ecosistema | Sort-Object Count -Descending
    foreach ($g in $porEco) {
        $nombres = ($g.Group | ForEach-Object { $_.Nombre } | Select-Object -First 12) -join ', '
        Write-Host ("    {0,-12} ({1}): {2}" -f $g.Name, $g.Count, $nombres) -ForegroundColor Gray
        if ($g.Count -gt 12) { Write-Host "                 ... y $($g.Count - 12) mas" -ForegroundColor DarkGray }
    }
}

function Write-InformeTexto {
    # Genera el informe completo como texto plano (para exportar).
    param([pscustomobject]$Modelo, [pscustomobject]$Despliegue)
    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine("INFORME DE ESTRUCTURA Y DESPLIEGUE")
    $null = $sb.AppendLine("Proyecto: $($Modelo.Nombre)")
    $null = $sb.AppendLine("Ruta: $($Modelo.Ruta)")
    $null = $sb.AppendLine("Tecnologias: $(($Modelo.Tipos) -join ', ')")
    $null = $sb.AppendLine("Archivos: $($Modelo.TotalArchivos) | Lineas: $($Modelo.TotalLineas)")
    $null = $sb.AppendLine()
    $null = $sb.AppendLine("COMPONENTES ($($Modelo.Componentes.Count))")
    foreach ($c in ($Modelo.Componentes | Sort-Object Nombre)) {
        $nivel = 0
        if ($Modelo.Niveles.ContainsKey($c.Id)) { $nivel = $Modelo.Niveles[$c.Id] }
        $null = $sb.AppendLine("  $($c.Id)  $($c.Nombre)  [$($c.Estereotipo)]  nivel=$nivel  $($c.Archivos) archivos, $($c.Lineas) lineas")
    }
    $null = $sb.AppendLine()
    $null = $sb.AppendLine("DEPENDENCIAS INTERNAS ($($Modelo.Dependencias.Count))")
    $nombrePorId = @{}
    foreach ($c in $Modelo.Componentes) { $nombrePorId[$c.Id] = $c.Nombre }
    foreach ($d in $Modelo.Dependencias) {
        $null = $sb.AppendLine("  $($nombrePorId[$d.Origen]) -> $($nombrePorId[$d.Destino])  ($($d.Detalle))")
    }
    $null = $sb.AppendLine()
    $null = $sb.AppendLine("CICLOS: $(if ($Modelo.Ciclos.Count) { ($Modelo.Ciclos -join '; ') } else { 'ninguno' })")
    $null = $sb.AppendLine()
    $null = $sb.AppendLine("NODOS DE DESPLIEGUE ($($Despliegue.Nodos.Count))")
    foreach ($n in $Despliegue.Nodos) {
        $null = $sb.AppendLine("  $($n.Id)  $($n.Nombre)  [$($n.Tipo)]  SO=$($n.So)  puertos=$(($n.Puertos | Sort-Object -Unique) -join ',')")
    }
    $null = $sb.AppendLine()
    $null = $sb.AppendLine("DESTINOS: $(($Despliegue.Destinos | ForEach-Object { $_.Nombre }) -join ', ')")
    $null = $sb.AppendLine("PIPELINES: $(($Despliegue.Pipelines | ForEach-Object { $_.Nombre }) -join ', ')")
    $null = $sb.AppendLine("DEPENDENCIAS EXTERNAS ($($Modelo.Externas.Count))")
    foreach ($e in $Modelo.Externas) {
        $null = $sb.AppendLine("  [$($e.Ecosistema)] $($e.Nombre) $($e.Version)")
    }
    return $sb.ToString()
}

function Export-DiagramaMermaid {
    # Exporta el diagrama de componentes en sintaxis Mermaid.
    param([pscustomobject]$Modelo)
    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('graph TD')
    $nombrePorId = @{}
    foreach ($c in $Modelo.Componentes) {
        $sanitizado = ($c.Nombre -replace '[^a-zA-Z0-9]', '_')
        $nombrePorId[$c.Id] = $sanitizado
        $null = $sb.AppendLine("  $($c.Id)[$($c.Nombre)]")
    }
    foreach ($d in $Modelo.Dependencias) {
        $null = $sb.AppendLine("  $($d.Origen) --> $($d.Destino)")
    }
    return $sb.ToString()
}

function Export-DespliegueMermaid {
    # Nodos detectados, sin fabricar conexiones de despliegue.
    param([pscustomobject]$Despliegue)
    $lineas=New-Object Collections.ArrayList
    [void]$lineas.Add('graph TD')
    foreach($n in $Despliegue.Nodos){
        $texto=$n.Nombre.Replace('&','&amp;').Replace('"','&quot;').Replace('<','&lt;').Replace('>','&gt;')
        [void]$lineas.Add("  $($n.Id)[`"$texto`"]")
    }
    if($Despliegue.PSObject.Properties['Conexiones']){
        foreach($c in $Despliegue.Conexiones){[void]$lineas.Add("  $($c.Origen) --> $($c.Destino)")}
    }
    return ($lineas -join "`n")
}
