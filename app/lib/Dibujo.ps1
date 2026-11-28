# Render de los diagramas a partir de la disposicion calculada por Layout.ps1.
#
# Hay dos salidas del mismo layout:
#   - GDI+ (System.Drawing) para dibujar en la ventana de Windows.
#   - SVG, que no depende de GDI+ y sirve para exportar y para verificar la
#     geometria en cualquier plataforma.
# Ambos consumen exactamente el mismo layout, de modo que lo que se ve en la
# ventana es lo que se exporta.

Set-StrictMode -Version Latest

# GDI+ (System.Drawing) no viene cargado en una sesion limpia de PowerShell.
# Sin esto fallan [System.Drawing.FontStyle], los parametros tipados con
# [System.Drawing.Bitmap] (que quedan sin resolver) y Get-Fuente. En
# plataformas sin System.Drawing se ignora: el render SVG no lo necesita.
try { Add-Type -AssemblyName System.Drawing -ErrorAction Stop } catch { }

$script:Paleta = @{
    Fondo      = '#181a21'
    Panel      = '#20232c'
    Caja       = '#2a2e39'
    Borde      = '#484e5e'
    Texto      = '#e6e8ee'
    TextoSuave = '#969caa'
    Flecha     = '#788091'
    Acento     = '#5ac8aa'
    Alerta     = '#eb696e'
    service    = '#46966e'
    interface  = '#a05faf'
    database   = '#4673be'
    library    = '#468c9b'
    test       = '#a58c3c'
    deployment = '#b4823c'
    application = '#5f6478'
    device     = '#785faf'
    container  = '#4682a5'
    executionEnvironment = '#46966e'
    cloudRegion = '#5aa0c8'
}

function Get-PaletaInterfaz {
    param([ValidateSet('Claro','Oscuro')][string]$Tema='Claro')
    if($Tema -eq 'Oscuro'){
        return @{Fondo='#161D29';Superficie='#202A3A';Lienzo='#141D2D';Texto='#E7EDF7';Secundario='#A8B7CC';Borde='#35465E';Accent='#7AA8FF';SurAccent='#10203C';Survol='#2C3B51';Selection='#31496B';Error='#FFAE9E';service='#65C5A6';database='#86AFFF';library='#6AC0CD';interface='#BD9AEB';test='#E3BB76';deployment='#E5AA82';application='#A8B7CC';device='#BD9AEB';container='#6AC0CD';executionEnvironment='#65C5A6';cloudRegion='#86AFFF'}
    }
    return @{Fondo='#F3F6FA';Superficie='#FFFFFF';Lienzo='#F7F9FC';Texto='#1C2C45';Secundario='#61728B';Borde='#D9E1EC';Accent='#356AE6';SurAccent='#FFFFFF';Survol='#E9F0FC';Selection='#DCE8FF';Error='#AC392C';service='#22755D';database='#3567B6';library='#2B7688';interface='#7952A8';test='#8B621E';deployment='#A15931';application='#596D87';device='#7952A8';container='#2B7688';executionEnvironment='#22755D';cloudRegion='#3567B6'}
}
function Set-TemaDiagrama {
    param([ValidateSet('Claro','Oscuro')][string]$Tema='Claro')
    $p=Get-PaletaInterfaz $Tema
    $script:Paleta=@{Fondo=$p.Lienzo;Panel=$p.Superficie;Caja=$p.Superficie;Borde=$p.Borde;Texto=$p.Texto;TextoSuave=$p.Secundario;Flecha=$p.Secundario;Acento=$p.Accent;Alerta=$p.Error}
    foreach($tipo in @('service','database','library','interface','test','deployment','application','device','container','executionEnvironment','cloudRegion')){$script:Paleta[$tipo]=$p[$tipo]}
}
Set-TemaDiagrama 'Claro'

function Get-ColorHex {
    param([string]$Estereotipo)
    if ($Estereotipo -and $script:Paleta.ContainsKey($Estereotipo)) { return $script:Paleta[$Estereotipo] }
    return $script:Paleta['application']
}

function Convert-AColor {
    param([string]$Hex)
    $h = $Hex.TrimStart('#')
    return [System.Drawing.Color]::FromArgb(
        [Convert]::ToInt32($h.Substring(0, 2), 16),
        [Convert]::ToInt32($h.Substring(2, 2), 16),
        [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Get-Fuente {
    # Devuelve una fuente disponible en el sistema. En Windows existe Segoe UI;
    # en Linux se cae a las genericas.
    param([float]$Tamano = 9, [string]$Estilo = 'Regular')
    $estilos = [System.Drawing.FontStyle]::$Estilo
    foreach ($nombre in @('Segoe UI', 'DejaVu Sans', 'Liberation Sans', 'Arial', 'Sans')) {
        try {
            $f = New-Object System.Drawing.Font($nombre, $Tamano, $estilos)
            if ($f.FontFamily.Name -eq $nombre -or $nombre -eq 'Sans') { return $f }
            $f.Dispose()
        } catch { }
    }
    return New-Object System.Drawing.Font([System.Drawing.FontFamily]::GenericSansSerif, $Tamano, $estilos)
}

function Get-TextoRecortado {
    param([string]$Texto, [int]$Maximo)
    if (-not $Texto) { return '' }
    if ($Texto.Length -le $Maximo) { return $Texto }
    return $Texto.Substring(0, $Maximo - 2) + '..'
}

# ------------------------------------------------------------------ GDI+
function Draw-CajaGdi {
    param(
        [System.Drawing.Graphics]$G,
        [pscustomobject]$Caja,
        [System.Drawing.Color]$ColorBorde,
        [string]$Titulo,
        [string[]]$Lineas
    )
    $r = New-Object System.Drawing.Rectangle($Caja.X, $Caja.Y, $Caja.Ancho, $Caja.Alto)
    $ruta = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 12
    $ruta.AddArc($r.X, $r.Y, $d, $d, 180, 90)
    $ruta.AddArc($r.Right - $d, $r.Y, $d, $d, 270, 90)
    $ruta.AddArc($r.Right - $d, $r.Bottom - $d, $d, $d, 0, 90)
    $ruta.AddArc($r.X, $r.Bottom - $d, $d, $d, 90, 90)
    $ruta.CloseFigure()

    $pincel = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.Caja))
    $lapiz = New-Object System.Drawing.Pen((Convert-AColor $script:Paleta.Borde), 1)
    $G.FillPath($pincel, $ruta)
    $G.DrawPath($lapiz, $ruta)
    $pincel.Dispose(); $lapiz.Dispose(); $ruta.Dispose()

    # Franja del estereotipo
    $franja = New-Object System.Drawing.Rectangle(($Caja.X + 1), ($Caja.Y + 3), 5, ($Caja.Alto - 6))
    $pb = New-Object System.Drawing.SolidBrush($ColorBorde)
    $G.FillRectangle($pb, $franja)
    $pb.Dispose()

    $fuenteTitulo = Get-Fuente -Tamano 11 -Estilo Bold
    $fuenteMeta = Get-Fuente -Tamano 9
    $pincelTitulo = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.Texto))
    $pincelMeta = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.TextoSuave))

    $G.DrawString($Titulo, $fuenteTitulo, $pincelTitulo, ($Caja.X + 16), ($Caja.Y + 12))
    $yy = $Caja.Y + 40
    foreach ($l in $Lineas) {
        $G.DrawString($l, $fuenteMeta, $pincelMeta, ($Caja.X + 16), $yy)
        $yy += 17
    }
    $pincelTitulo.Dispose(); $pincelMeta.Dispose()
    $fuenteTitulo.Dispose(); $fuenteMeta.Dispose()
}

function Draw-FlechaGdi {
    param(
        [System.Drawing.Graphics]$G,
        [pscustomobject]$Origen,
        [pscustomobject]$Destino
    )
    $lapiz = New-Object System.Drawing.Pen((Convert-AColor $script:Paleta.Flecha), 1.6)
    $lapiz.DashStyle=[System.Drawing.Drawing2D.DashStyle]::Dash
    $lapiz.CustomEndCap = New-Object System.Drawing.Drawing2D.AdjustableArrowCap(4, 4, $true)

    $coordenadas=Get-PuntosConexion -Origen $Origen -Destino $Destino
    $puntos=@(foreach($p in $coordenadas.Puntos){New-Object System.Drawing.Point([int]$p[0],[int]$p[1])})
    $G.DrawLines($lapiz,[System.Drawing.Point[]]$puntos)
    $lapiz.Dispose()
}

function Get-PuntosConexion {
    # Una unica ruta ortogonal para la ventana, PNG y SVG.
    param([pscustomobject]$Origen,[pscustomobject]$Destino)
    if($Origen.Y -eq $Destino.Y){
        $derecha=$Destino.X -gt $Origen.X
        $x1=if($derecha){$Origen.X+$Origen.Ancho}else{$Origen.X}
        $x2=if($derecha){$Destino.X}else{$Destino.X+$Destino.Ancho}
        return [pscustomobject]@{Puntos=@(@($x1,($Origen.Y+[int]($Origen.Alto/2))),@($x2,($Destino.Y+[int]($Destino.Alto/2))))}
    }
    $baja=$Destino.Y -gt $Origen.Y
    $x1=$Origen.X+[int]($Origen.Ancho/2);$x2=$Destino.X+[int]($Destino.Ancho/2)
    $y1=if($baja){$Origen.Y+$Origen.Alto}else{$Origen.Y}
    $y2=if($baja){$Destino.Y}else{$Destino.Y+$Destino.Alto}
    $medio=[int](($y1+$y2)/2)
    return [pscustomobject]@{Puntos=@(@($x1,$y1),@($x1,$medio),@($x2,$medio),@($x2,$y2))}
}
function Get-RutaConexionSvg {
    param([pscustomobject]$Origen,[pscustomobject]$Destino)
    $puntos=(Get-PuntosConexion $Origen $Destino).Puntos
    $partes=for($i=0;$i -lt $puntos.Count;$i++){"$(if($i -eq 0){'M'}else{'L'}) $($puntos[$i][0]) $($puntos[$i][1])"}
    return ($partes -join ' ')
}

function Draw-DiagramaComponentes {
    # Dibuja el diagrama de componentes en un Bitmap (para la ventana o PNG).
    param([pscustomobject]$Modelo, [pscustomobject]$Layout, [int]$DesplazamientoY = 0)

    $bmp = New-Object System.Drawing.Bitmap($Layout.Ancho, [Math]::Max($Layout.Alto, 200))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $g.Clear((Convert-AColor $script:Paleta.Fondo))

    $fuenteTitulo = Get-Fuente -Tamano 16 -Estilo Bold
    $fuenteNota = Get-Fuente -Tamano 9
    $pTitulo = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.Texto))
    $pSuave = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.TextoSuave))

    if ($Layout.Vacio) {
        $g.DrawString('Sin componentes de codigo en este proyecto.', $fuenteNota, $pSuave, 30, 40)
        $pTitulo.Dispose(); $pSuave.Dispose(); $fuenteTitulo.Dispose(); $fuenteNota.Dispose()
        $g.Dispose(); return $bmp
    }

    $g.DrawString('Diagrama de componentes', $fuenteTitulo, $pTitulo, 30, 16)
    $sub = "$($Modelo.Componentes.Count) componentes - $($Modelo.TotalArchivos) archivos - $($Modelo.TotalLineas) lineas"
    if ($Modelo.Tipos.Count -gt 0) { $sub += " - " + ($Modelo.Tipos -join ', ') }
    $g.DrawString((Get-TextoRecortado $sub 120), $fuenteNota, $pSuave, 30, 44)

    foreach ($et in $Layout.Etiquetas) {
        $g.DrawString($et.Texto, $fuenteNota, $pSuave, $et.X, $et.Y)
    }
    $pTitulo.Dispose(); $pSuave.Dispose()

    foreach ($f in $Layout.Flechas) { Draw-FlechaGdi -G $g -Origen $f.Origen -Destino $f.Destino }

    foreach ($clave in $Layout.Cajas.Keys) {
        $caja = $Layout.Cajas[$clave]
        $c = $caja.Componente
        $color = Convert-AColor (Get-ColorHex $c.Estereotipo)
        $lineas = @(
            "$($c.Estereotipo)",
            "$($c.Id) / $($c.Lenguaje)",
            "$($c.Archivos) archivos / $($c.Lineas) lineas"
        )
        Draw-CajaGdi -G $g -Caja $caja -ColorBorde $color -Titulo (Get-TextoRecortado $c.Nombre 28) -Lineas $lineas
    }

    if ($Modelo.Ciclos.Count -gt 0) {
        $fuenteAlerta = Get-Fuente -Tamano 9 -Estilo Bold
        $pAlerta = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.Alerta))
        $g.DrawString("Ciclos de dependencia: $($Modelo.Ciclos.Count)", $fuenteAlerta, $pAlerta, 30, ($Layout.Alto - 30))
        $pAlerta.Dispose(); $fuenteAlerta.Dispose()
    }

    $fuenteTitulo.Dispose(); $fuenteNota.Dispose()
    $g.Dispose()
    return $bmp
}

function Draw-DiagramaDespliegue {
    # Dibuja el diagrama de despliegue en un Bitmap.
    param([pscustomobject]$Modelo, [pscustomobject]$Despliegue, [pscustomobject]$Layout)

    $bmp = New-Object System.Drawing.Bitmap($Layout.Ancho, [Math]::Max($Layout.Alto, 200))
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $g.Clear((Convert-AColor $script:Paleta.Fondo))

    $fuenteTitulo = Get-Fuente -Tamano 16 -Estilo Bold
    $fuenteNota = Get-Fuente -Tamano 9
    $pTitulo = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.Texto))
    $pSuave = New-Object System.Drawing.SolidBrush((Convert-AColor $script:Paleta.TextoSuave))

    if ($Layout.Vacio) {
        $g.DrawString('Sin nodos de despliegue detectados.', $fuenteNota, $pSuave, 30, 40)
        $pTitulo.Dispose(); $pSuave.Dispose(); $fuenteTitulo.Dispose(); $fuenteNota.Dispose()
        $g.Dispose(); return $bmp
    }

    $g.DrawString('Diagrama de despliegue', $fuenteTitulo, $pTitulo, 30, 16)
    $destinos = if ($Despliegue.Destinos.Count) { ($Despliegue.Destinos | ForEach-Object { $_.Nombre }) -join ', ' } else { 'local' }
    $g.DrawString("Publicacion: $destinos", $fuenteNota, $pSuave, 30, 44)

    foreach ($et in $Layout.Etiquetas) {
        $g.DrawString($et.Texto, $fuenteNota, $pSuave, $et.X, $et.Y)
    }

    foreach ($f in $Layout.Flechas) { Draw-FlechaGdi -G $g -Origen $f.Origen -Destino $f.Destino }

    foreach ($clave in $Layout.Cajas.Keys) {
        $caja = $Layout.Cajas[$clave]
        $n = $caja.Nodo
        $color = Convert-AColor (Get-ColorHex $n.Tipo)
        $lineas = New-Object System.Collections.ArrayList
        if ($n.So) { $null = $lineas.Add((Get-TextoRecortado $n.So 34)) }
        $puertos = if ($n.Puertos -and $n.Puertos.Count) { "puertos: " + (($n.Puertos | Sort-Object -Unique) -join ', ') } else { 'sin puertos' }
        $null = $lineas.Add($puertos)
        if ($n.Artefactos.Count -gt 0) { $null = $lineas.Add((Get-TextoRecortado (($n.Artefactos) -join ', ') 36)) }
        Draw-CajaGdi -G $g -Caja $caja -ColorBorde $color -Titulo (Get-TextoRecortado $n.Nombre 30) -Lineas @($lineas)
    }

    if ($Despliegue.Pipelines.Count -gt 0) {
        $texto = "Integracion continua: " + (($Despliegue.Pipelines | ForEach-Object { $_.Nombre }) -join ', ')
        $g.DrawString((Get-TextoRecortado $texto 130), $fuenteNota, $pSuave, 30, ($Layout.Alto - 34))
    }

    $pTitulo.Dispose(); $pSuave.Dispose()
    $fuenteTitulo.Dispose(); $fuenteNota.Dispose()
    $g.Dispose()
    return $bmp
}

# ------------------------------------------------------------------ SVG
function Convert-AXml {
    param([string]$Texto)
    return $Texto.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

function Export-DiagramaComponentesSvg {
    # Exporta el diagrama de componentes a SVG. Consume el mismo layout que la
    # ventana, de modo que ambos representan lo mismo.
    param([pscustomobject]$Modelo, [pscustomobject]$Layout, [string]$RutaArchivo)

    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    $null = $sb.AppendLine("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$($Layout.Ancho)`" height=`"$($Layout.Alto)`" viewBox=`"0 0 $($Layout.Ancho) $($Layout.Alto)`">")
    $null = $sb.AppendLine("<rect width=`"100%`" height=`"100%`" fill=`"$($script:Paleta.Fondo)`"/>")
    $null = $sb.AppendLine('<defs><marker id="p" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse"><path d="M 0 0 L 10 5 L 0 10 z" fill="#788091"/></marker></defs>')
    $null = $sb.AppendLine("<g font-family=`"Segoe UI, DejaVu Sans, sans-serif`">")
    $null = $sb.AppendLine("<text x=`"30`" y=`"36`" fill=`"$($script:Paleta.Texto)`" font-size=`"22`" font-weight=`"bold`">Diagrama de componentes</text>")

    if ($Layout.Vacio) {
        $null = $sb.AppendLine("<text x=`"30`" y=`"70`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"13`">Sin componentes de codigo en este proyecto.</text>")
    } else {
        $sub = "$($Modelo.Componentes.Count) componentes - $($Modelo.TotalArchivos) archivos - $($Modelo.TotalLineas) lineas"
        if ($Modelo.Tipos.Count -gt 0) { $sub += " - " + ($Modelo.Tipos -join ', ') }
        $null = $sb.AppendLine("<text x=`"30`" y=`"60`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"12`">$(Convert-AXml (Get-TextoRecortado $sub 130))</text>")

        foreach ($et in $Layout.Etiquetas) {
            $null = $sb.AppendLine("<text x=`"$($et.X)`" y=`"$($et.Y + 12)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml $et.Texto)</text>")
        }

        foreach ($f in $Layout.Flechas) {
            $ruta=Get-RutaConexionSvg -Origen $f.Origen -Destino $f.Destino
            $null = $sb.AppendLine("<path d=`"$ruta`" stroke=`"$($script:Paleta.Flecha)`" stroke-width=`"1.6`" stroke-dasharray=`"5 4`" fill=`"none`" marker-end=`"url(#p)`"/>")
        }

        # Cajas
        foreach ($clave in $Layout.Cajas.Keys) {
            $caja = $Layout.Cajas[$clave]
            $c = $caja.Componente
            $color = Get-ColorHex $c.Estereotipo
            $null = $sb.AppendLine("<rect x=`"$($caja.X)`" y=`"$($caja.Y)`" width=`"$($caja.Ancho)`" height=`"$($caja.Alto)`" rx=`"6`" fill=`"$($script:Paleta.Caja)`" stroke=`"$($script:Paleta.Borde)`" stroke-width=`"1`"/>")
            $null = $sb.AppendLine("<rect x=`"$($caja.X + 1)`" y=`"$($caja.Y + 3)`" width=`"5`" height=`"$($caja.Alto - 6)`" fill=`"$color`"/>")
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + 28)`" fill=`"$($script:Paleta.Texto)`" font-size=`"13`" font-weight=`"bold`">$(Convert-AXml (Get-TextoRecortado $c.Nombre 28))</text>")
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + 53)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml $c.Estereotipo)</text>")
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + 70)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml ("$($c.Id) / $($c.Lenguaje)"))</text>")
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + 87)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"12`">$($c.Archivos) archivos / $($c.Lineas) lineas</text>")
        }

        if ($Modelo.Ciclos.Count -gt 0) {
            $null = $sb.AppendLine("<text x=`"30`" y=`"$($Layout.Alto - 20)`" fill=`"$($script:Paleta.Alerta)`" font-size=`"12`">Ciclos de dependencia: $($Modelo.Ciclos.Count)</text>")
        }
    }

    $null = $sb.AppendLine('</g></svg>')
    Set-Content -LiteralPath $RutaArchivo -Value $sb.ToString() -Encoding UTF8
    return $RutaArchivo
}

function Export-DiagramaDespliegueSvg {
    param([pscustomobject]$Modelo, [pscustomobject]$Despliegue, [pscustomobject]$Layout, [string]$RutaArchivo)

    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    $null = $sb.AppendLine("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$($Layout.Ancho)`" height=`"$($Layout.Alto)`" viewBox=`"0 0 $($Layout.Ancho) $($Layout.Alto)`">")
    $null = $sb.AppendLine("<rect width=`"100%`" height=`"100%`" fill=`"$($script:Paleta.Fondo)`"/>")
    $null = $sb.AppendLine('<defs><marker id="p" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse"><path d="M 0 0 L 10 5 L 0 10 z" fill="#788091"/></marker></defs>')
    $null = $sb.AppendLine("<g font-family=`"Segoe UI, DejaVu Sans, sans-serif`">")
    $null = $sb.AppendLine("<text x=`"30`" y=`"36`" fill=`"$($script:Paleta.Texto)`" font-size=`"22`" font-weight=`"bold`">Diagrama de despliegue</text>")

    if ($Layout.Vacio) {
        $null = $sb.AppendLine("<text x=`"30`" y=`"70`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"13`">Sin nodos de despliegue detectados.</text>")
    } else {
        $destinos = if ($Despliegue.Destinos.Count) { ($Despliegue.Destinos | ForEach-Object { $_.Nombre }) -join ', ' } else { 'local' }
        $null = $sb.AppendLine("<text x=`"30`" y=`"60`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"12`">Publicacion: $(Convert-AXml $destinos)</text>")

        foreach ($et in $Layout.Etiquetas) {
            $null = $sb.AppendLine("<text x=`"$($et.X)`" y=`"$($et.Y + 12)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml $et.Texto)</text>")
        }

        foreach ($f in $Layout.Flechas) {
            $ruta=Get-RutaConexionSvg -Origen $f.Origen -Destino $f.Destino
            $null = $sb.AppendLine("<path d=`"$ruta`" stroke=`"$($script:Paleta.Flecha)`" stroke-width=`"1.6`" stroke-dasharray=`"5 4`" fill=`"none`" marker-end=`"url(#p)`"/>")
        }

        foreach ($clave in $Layout.Cajas.Keys) {
            $caja = $Layout.Cajas[$clave]
            $n = $caja.Nodo
            $color = Get-ColorHex $n.Tipo
            $null = $sb.AppendLine("<rect x=`"$($caja.X)`" y=`"$($caja.Y)`" width=`"$($caja.Ancho)`" height=`"$($caja.Alto)`" rx=`"6`" fill=`"$($script:Paleta.Caja)`" stroke=`"$($script:Paleta.Borde)`" stroke-width=`"1`"/>")
            $null = $sb.AppendLine("<rect x=`"$($caja.X + 1)`" y=`"$($caja.Y + 3)`" width=`"5`" height=`"$($caja.Alto - 6)`" fill=`"$color`"/>")
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + 28)`" fill=`"$($script:Paleta.Texto)`" font-size=`"13`" font-weight=`"bold`">$(Convert-AXml (Get-TextoRecortado $n.Nombre 30))</text>")
            $yy = 53
            if ($n.So) {
                $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + $yy)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml (Get-TextoRecortado $n.So 34))</text>")
                $yy += 17
            }
            $puertos = if ($n.Puertos -and $n.Puertos.Count) { "puertos: " + (($n.Puertos | Sort-Object -Unique) -join ', ') } else { 'sin puertos' }
            $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + $yy)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml $puertos)</text>")
            $yy += 17
            if ($n.Artefactos.Count -gt 0) {
                $null = $sb.AppendLine("<text x=`"$($caja.X + 16)`" y=`"$($caja.Y + $yy)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"11`">$(Convert-AXml (Get-TextoRecortado (($n.Artefactos) -join ', ') 36))</text>")
            }
        }

        if ($Despliegue.Pipelines.Count -gt 0) {
            $texto = "Integracion continua: " + (($Despliegue.Pipelines | ForEach-Object { $_.Nombre }) -join ', ')
            $null = $sb.AppendLine("<text x=`"30`" y=`"$($Layout.Alto - 24)`" fill=`"$($script:Paleta.TextoSuave)`" font-size=`"12`">$(Convert-AXml (Get-TextoRecortado $texto 130))</text>")
        }
    }

    $null = $sb.AppendLine('</g></svg>')
    Set-Content -LiteralPath $RutaArchivo -Value $sb.ToString() -Encoding UTF8
    return $RutaArchivo
}

function Export-DiagramaPng {
    param([System.Drawing.Bitmap]$Bitmap, [string]$RutaArchivo)
    $Bitmap.Save($RutaArchivo, [System.Drawing.Imaging.ImageFormat]::Png)
    return $RutaArchivo
}

function New-ImagenZoom {
    # La imagen devuelta pertenece al llamador y debe liberarse con Dispose.
    param([System.Drawing.Bitmap]$Original, [ValidateRange(0.05,3.0)][double]$Factor)
    $imagen=New-Object System.Drawing.Bitmap([Math]::Max(1,[int]($Original.Width*$Factor)),[Math]::Max(1,[int]($Original.Height*$Factor)))
    $g=[System.Drawing.Graphics]::FromImage($imagen)
    try { $g.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic; $g.DrawImage($Original,0,0,$imagen.Width,$imagen.Height) } finally { $g.Dispose() }
    return $imagen
}

