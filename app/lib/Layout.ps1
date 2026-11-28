# Calculo de la disposicion de los diagramas.
#
# Este modulo es puro: no dibuja nada, solo decide donde va cada caja y cada
# flecha. Lo consumen el render de la ventana (GDI+) y el exportador SVG, de
# modo que ambos muestran exactamente lo mismo y la geometria se puede probar
# sin interfaz grafica.

Set-StrictMode -Version Latest

$script:Geometria = @{
    AnchoCajaComponente = 272
    AltoCajaComponente  = 104
    AnchoCajaNodo       = 272
    AltoCajaNodo        = 112
    SeparacionX         = 26
    SeparacionY         = 150
    SeparacionYNodos    = 46
    Margen              = 30
    AltoCabecera        = 104
}

function Get-LayoutComponentes {
    # Devuelve la disposicion del diagrama de componentes.
    # Las cajas se agrupan por nivel de dependencia; el nivel mas alto queda
    # arriba y las flechas bajan hacia las dependencias.
    param(
        [pscustomobject]$Modelo,
        [int]$Ancho = 1100
    )

    $geo = $script:Geometria
    $margen = $geo.Margen
    $anchoCaja = $geo.AnchoCajaComponente
    $altoCaja = $geo.AltoCajaComponente
    $sepX = $geo.SeparacionX

    $cajas = @{}
    $etiquetasNivel = New-Object System.Collections.ArrayList

    if ($Modelo.Componentes.Count -eq 0) {
        return [pscustomobject]@{
            Ancho = $Ancho; Alto = 220; Cajas = @{}; Flechas = @()
            Etiquetas = @(); Vacio = $true
        }
    }

    # Agrupar por nivel
    $porNivel = @{}
    foreach ($c in $Modelo.Componentes) {
        $n = 0
        if ($Modelo.Niveles.ContainsKey($c.Id)) { $n = $Modelo.Niveles[$c.Id] }
        if (-not $porNivel.ContainsKey($n)) { $porNivel[$n] = New-Object System.Collections.ArrayList }
        $null = $porNivel[$n].Add($c)
    }
    $niveles = @($porNivel.Keys | Sort-Object -Descending)

    $Ancho = [Math]::Max($Ancho, $anchoCaja + 2 * $margen)
    $maxPorFila = [Math]::Max(1, [int][Math]::Floor(($Ancho - 2 * $margen + $sepX) / ($anchoCaja + $sepX)))
    $y = $geo.AltoCabecera

    foreach ($nivel in $niveles) {
        $componentesFila = @($porNivel[$nivel] | Sort-Object Nombre)

        # Etiqueta del nivel
        $etiqueta = if ($nivel -eq 0) { 'Nivel 0 (base)' } else { "Nivel $nivel" }
        $null = $etiquetasNivel.Add([pscustomobject]@{ Texto = $etiqueta; X = $margen; Y = ($y - 16) })

        # Repartir en varias lineas si no caben
        for ($i = 0; $i -lt $componentesFila.Count; $i += $maxPorFila) {
            $fin = [Math]::Min($i + $maxPorFila, $componentesFila.Count) - 1
            $fila = @($componentesFila[$i..$fin])
            $anchoFila = ($fila.Count * $anchoCaja) + (($fila.Count - 1) * $sepX)
            $x = [int](($Ancho - $anchoFila) / 2)
            foreach ($c in $fila) {
                $cajas[$c.Id] = [pscustomobject]@{
                    X = $x; Y = $y; Ancho = $anchoCaja; Alto = $altoCaja
                    Componente = $c
                }
                $x += $anchoCaja + $sepX
            }
            $y += $altoCaja + 26
        }
        $y += $geo.SeparacionY - $altoCaja - 26 + 22
    }

    $altoTotal = $y + 60
    if ($Modelo.Ciclos.Count -gt 0) { $altoTotal += 20 }

    $flechas = New-Object System.Collections.ArrayList
    foreach ($d in $Modelo.Dependencias) {
        if ($cajas.ContainsKey($d.Origen) -and $cajas.ContainsKey($d.Destino)) {
            $null = $flechas.Add([pscustomobject]@{
                Origen = $cajas[$d.Origen]; Destino = $cajas[$d.Destino]; Detalle = $d.Detalle
            })
        }
    }

    return [pscustomobject]@{
        Ancho = $Ancho; Alto = $altoTotal; Cajas = $cajas
        Flechas = $flechas; Etiquetas = @($etiquetasNivel); Vacio = $false
    }
}

function Get-LayoutDespliegue {
    # Devuelve la disposicion del diagrama de despliegue, por capas.
    param(
        [pscustomobject]$Modelo,
        [pscustomobject]$Despliegue,
        [int]$Ancho = 1100
    )

    $geo = $script:Geometria
    $margen = $geo.Margen
    $anchoCaja = $geo.AnchoCajaNodo
    $altoCaja = $geo.AltoCajaNodo
    $sepX = $geo.SeparacionX

    $capas = [ordered]@{
        'device'               = 'Dispositivos'
        'container'            = 'Contenedores'
        'executionEnvironment' = 'Servidores / entornos'
        'cloudRegion'          = 'Nube'
    }

    $cajas = @{}
    $etiquetas = New-Object System.Collections.ArrayList

    $Ancho = [Math]::Max($Ancho, $anchoCaja + 2 * $margen)
    $maxPorFila = [Math]::Max(1, [int][Math]::Floor(($Ancho - 2 * $margen + $sepX) / ($anchoCaja + $sepX)))
    $y = $geo.AltoCabecera
    $ordenNodos = New-Object System.Collections.ArrayList

    foreach ($tipo in $capas.Keys) {
        $nodos = @($Despliegue.Nodos | Where-Object { $_.Tipo -eq $tipo })
        if ($nodos.Count -eq 0) { continue }

        $null = $etiquetas.Add([pscustomobject]@{ Texto = $capas[$tipo].ToUpper(); X = $margen; Y = ($y - 16) })

        for ($i = 0; $i -lt $nodos.Count; $i += $maxPorFila) {
            $fin = [Math]::Min($i + $maxPorFila, $nodos.Count) - 1
            $grupo = @($nodos[$i..$fin])
            $anchoFila = ($grupo.Count * $anchoCaja) + (($grupo.Count - 1) * $sepX)
            $x = [int](($Ancho - $anchoFila) / 2)
            foreach ($n in $grupo) {
                $cajas[$n.Id] = [pscustomobject]@{
                    X = $x; Y = $y; Ancho = $anchoCaja; Alto = $altoCaja; Nodo = $n
                }
                $null = $ordenNodos.Add($n.Id)
                $x += $anchoCaja + $sepX
            }
            $y += $altoCaja + 12
        }
        $y += $geo.SeparacionYNodos
    }

    if ($cajas.Count -eq 0) {
        return [pscustomobject]@{
            Ancho = $Ancho; Alto = 220; Cajas = @{}; Flechas = @()
            Etiquetas = @(); Vacio = $true
        }
    }

    $altoTotal = $y + 70
    if ($Despliegue.Pipelines.Count -gt 0) { $altoTotal += 26 }

    # Solo dibujar relaciones explicitas. El orden visual de los nodos no
    # demuestra una conexion de red ni una relacion de despliegue.
    $flechas = New-Object System.Collections.ArrayList
    if ($Despliegue.PSObject.Properties['Conexiones']) {
        foreach($relacion in $Despliegue.Conexiones) {
            if($cajas.ContainsKey($relacion.Origen) -and $cajas.ContainsKey($relacion.Destino)) {
                $null=$flechas.Add([pscustomobject]@{Origen=$cajas[$relacion.Origen];Destino=$cajas[$relacion.Destino];Detalle='Relacion explicita'})
            }
        }
    }

    return [pscustomobject]@{
        Ancho = $Ancho; Alto = $altoTotal; Cajas = $cajas
        Flechas = $flechas; Etiquetas = @($etiquetas); Vacio = $false
    }
}

function Test-SolapamientoLayout {
    # Comprueba que ninguna caja se solape con otra. Es la invariante visual
    # que un diagrama debe cumplir siempre.
    param([pscustomobject]$Layout)
    $rects = @()
    foreach ($clave in $Layout.Cajas.Keys) {
        $c = $Layout.Cajas[$clave]
        $rects += ,@($clave, $c.X, $c.Y, $c.Ancho, $c.Alto)
    }
    $choques = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $rects.Count; $i++) {
        for ($j = $i + 1; $j -lt $rects.Count; $j++) {
            $a = $rects[$i]; $b = $rects[$j]
            $solapaX = ($a[1] -lt ($b[1] + $b[3])) -and (($a[1] + $a[3]) -gt $b[1])
            $solapaY = ($a[2] -lt ($b[2] + $b[4])) -and (($a[2] + $a[4]) -gt $b[2])
            if ($solapaX -and $solapaY) { $null = $choques.Add("$($a[0]) con $($b[0])") }
        }
    }
    return @($choques)
}

function Test-DentroDelLienzo {
    # Comprueba que todas las cajas caben dentro del lienzo.
    param([pscustomobject]$Layout)
    $fuera = New-Object System.Collections.ArrayList
    foreach ($clave in $Layout.Cajas.Keys) {
        $c = $Layout.Cajas[$clave]
        if ($c.X -lt 0 -or $c.Y -lt 0 -or ($c.X + $c.Ancho) -gt $Layout.Ancho -or ($c.Y + $c.Alto) -gt $Layout.Alto) {
            $null = $fuera.Add($clave)
        }
    }
    return @($fuera)
}
