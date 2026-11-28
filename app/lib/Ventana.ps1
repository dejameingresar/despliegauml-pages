# Estudio de arquitectura en Windows Forms. Motor y layout compartidos.
Set-StrictMode -Version Latest
$script:RutaLibInterfaz=$PSScriptRoot
function Start-TrabajoInterfaz {
    param([string]$Ruta,[string]$DirectorioLib,[string]$Historial,[bool]$SinHistorial,[string]$Nombre)
    if(-not [IO.Path]::IsPathRooted($Ruta)){$Ruta=Join-Path (Get-Location).Path $Ruta}
    if($Historial -and -not [IO.Path]::IsPathRooted($Historial)){$Historial=Join-Path (Get-Location).Path $Historial}
    $ps=[PowerShell]::Create()
    $codigo=@'
param($lib,$ruta,$historial,$sinHistorial,$nombre)
$ErrorActionPreference='Stop'
. (Join-Path $lib 'Analizador.ps1')
. (Join-Path $lib 'Despliegue.ps1')
. (Join-Path $lib 'Persistencia.ps1')
$opciones=@{Ruta=$ruta;SinHistorial=[bool]$sinHistorial}
if($historial){$opciones.BaseDatos=$historial}
if($nombre){$opciones.NombreSugerido=$nombre}
Invoke-AnalisisRegistrado @opciones
'@
    [void]$ps.AddScript($codigo).AddArgument($DirectorioLib).AddArgument($Ruta).AddArgument($Historial).AddArgument($SinHistorial).AddArgument($Nombre)
    try{$handle=$ps.BeginInvoke();return @{PowerShell=$ps;Handle=$handle}}catch{$ps.Dispose();throw}
}
function New-FormularioPrincipal {
    param([pscustomobject]$Modelo,[pscustomobject]$Despliegue,[pscustomobject]$LayoutComponentes,[pscustomobject]$LayoutDespliegue,[string]$NombreProyecto,[string]$RutaInicial,[string]$Historial,[switch]$SinHistorial)
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $fnDibujarComponentes = (Get-Command Draw-DiagramaComponentes -CommandType Function).ScriptBlock
    $fnExportarPng = (Get-Command Export-DiagramaPng -CommandType Function).ScriptBlock
    $fnExportarSvg = (Get-Command Export-DiagramaComponentesSvg -CommandType Function).ScriptBlock
    $fnInforme = (Get-Command Write-InformeTexto -CommandType Function).ScriptBlock
    $fnDibujarDespliegue=(Get-Command Draw-DiagramaDespliegue).ScriptBlock
    $fnSvgDespliegue=(Get-Command Export-DiagramaDespliegueSvg).ScriptBlock
    $fnMermaid=(Get-Command Export-DiagramaMermaid).ScriptBlock
    $fnMermaidDespliegue=(Get-Command Export-DespliegueMermaid).ScriptBlock
    $fnLayoutComp=(Get-Command Get-LayoutComponentes).ScriptBlock
    $fnLayoutDesp=(Get-Command Get-LayoutDespliegue).ScriptBlock
    $fnTema=(Get-Command Set-TemaDiagrama).ScriptBlock
    $fnPaleta=(Get-Command Get-PaletaInterfaz).ScriptBlock
    $fnTrabajo=(Get-Command Start-TrabajoInterfaz).ScriptBlock
    $directorioLib=$script:RutaLibInterfaz
    $estado=@{Modelo=$Modelo;Despliegue=$Despliegue;Layouts=@($LayoutComponentes,$LayoutDespliegue);Imagenes=@{};Tema='Claro';Zoom=1.0;Seleccion='';Ocupado=$false;Error='';Advertencias=@();Trabajo=$null;Ruta=$RutaInicial;Historial=$Historial;SinHistorial=[bool]$SinHistorial;Cerrando=$false;Actualizando=$false;Colores=@{};DuracionMs=$null}
    if($Modelo){$estado.Ruta=$Modelo.Ruta}
    $form=New-Object Windows.Forms.Form
    $form.Name='DespliegaUML';$form.Text='DespliegaUML - Estudio 2';$form.StartPosition='CenterScreen'
    $form.Size=New-Object Drawing.Size(1480,940);$form.MinimumSize=New-Object Drawing.Size(1060,700)
    $form.KeyPreview=$true;$form.AutoScaleMode='Dpi'
    $fuentes=New-Object Collections.ArrayList
    foreach($tam in @(9,10,11,14,20,22)){[void]$fuentes.Add((New-Object Drawing.Font('Segoe UI',$tam)))}
    $fontNormal=$fuentes[1];$fontPequena=$fuentes[0];$fontTitulo=$fuentes[4];$fontDato=$fuentes[5]
    $form.Font=$fontNormal
    $ayuda=New-Object Windows.Forms.ToolTip;$ayuda.AutoPopDelay=8000;$ayuda.InitialDelay=350
    $botones=New-Object Collections.ArrayList
    function New-Boton {
        param([string]$Texto,[string]$Nombre,[int]$Ancho=120,[bool]$Primario=$false)
        $b=New-Object Windows.Forms.Button
        $b.Text=$Texto;$b.Name=$Nombre;$b.AccessibleName=$Texto.Replace('&','');$b.Size=New-Object Drawing.Size($Ancho,36)
        $b.FlatStyle='Flat';$b.FlatAppearance.BorderSize=1;$b.Cursor='Hand';$b.Margin=New-Object Windows.Forms.Padding(4)
        $colorTexto=[Drawing.Color]::FromArgb(28,44,69)
        $b.ForeColor = $colorTexto
        $b.Tag=@{Primario=$Primario};[void]$botones.Add($b)
        return $b
    }
    function New-Texto {
        param([string]$Texto,[string]$Nombre,[int]$Alto=28)
        $l=New-Object Windows.Forms.Label;$l.Text=$Texto;$l.Name=$Nombre;$l.Dock='Top';$l.Height=$Alto
        $l.AutoEllipsis=$true;$l.TextAlign='MiddleLeft';return $l
    }
    $raiz=New-Object Windows.Forms.TableLayoutPanel;$raiz.Dock='Fill';$raiz.ColumnCount=2;$raiz.RowCount=1
    [void]$raiz.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Absolute',224)))
    [void]$raiz.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',100)))
    [void]$raiz.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
    $raiz.Padding=New-Object Windows.Forms.Padding(0);$raiz.Margin=New-Object Windows.Forms.Padding(0)
    $lateral=New-Object Windows.Forms.Panel;$lateral.Name='explorador';$lateral.Dock='Fill';$lateral.Margin=New-Object Windows.Forms.Padding(0)
    $lateral.Padding=New-Object Windows.Forms.Padding(18,20,18,14)
    $marca=New-Texto 'DespliegaUML' 'marca' 32;$marca.Font=$fuentes[3]
    $edicion=New-Texto 'Estudio de arquitectura / 2' 'edicion' 28;$edicion.Font=$fontPequena
    $rotuloProyecto=New-Texto 'Proyecto abierto' 'rotulo-proyecto' 32
    $nombreLateral=New-Texto 'Sin proyecto' 'nombre-lateral' 44
    $rotuloExplorar=New-Texto 'Explorador' 'rotulo-explorador' 34
    $buscar=New-Object Windows.Forms.TextBox;$buscar.BorderStyle='FixedSingle';$buscar.Name='buscar-elemento';$buscar.Dock='Top';$buscar.AccessibleName='Buscar componente o nodo';$buscar.Height=30
    $ayuda.SetToolTip($buscar,'Filtrar elementos por nombre, identificador o tipo.')
    $lista=New-Object Windows.Forms.ListBox;$lista.Name='lista-elementos';$lista.Dock='Fill';$lista.BorderStyle='None';$lista.ItemHeight=30
    $lista.DrawMode='OwnerDrawFixed';$lista.IntegralHeight=$false;$lista.AccessibleName='Elementos del diagrama activo';$lista.DisplayMember='Nombre'
    $arribaLateral=New-Object Windows.Forms.Panel;$arribaLateral.Dock='Top';$arribaLateral.Height=226
    foreach($c in @($buscar,$rotuloExplorar,$nombreLateral,$rotuloProyecto,$edicion,$marca)){$arribaLateral.Controls.Add($c)}
    $abajoLateral=New-Object Windows.Forms.Panel;$abajoLateral.Dock='Bottom';$abajoLateral.Height=98
    $tema=New-Boton 'Tema oscuro' 'tema' 180;$tema.Dock='Bottom'
    $acerca=New-Texto 'Motor PowerShell' 'motor' 42;$acerca.Font=$fontPequena
    $abajoLateral.Controls.Add($tema);$abajoLateral.Controls.Add($acerca)
    $lateral.Controls.Add($lista);$lateral.Controls.Add($arribaLateral);$lateral.Controls.Add($abajoLateral)
    $principal=New-Object Windows.Forms.TableLayoutPanel;$principal.Dock='Fill';$principal.ColumnCount=1;$principal.RowCount=5
    [void]$principal.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',100)))
    $principal.Margin=New-Object Windows.Forms.Padding(0);$principal.Padding=New-Object Windows.Forms.Padding(24,14,24,8)
    foreach($alto in @(112,88,54)){[void]$principal.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',$alto)))}
    [void]$principal.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
    [void]$principal.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',38)))
    $cabecera=New-Object Windows.Forms.Panel;$cabecera.Dock='Fill';$cabecera.Margin=New-Object Windows.Forms.Padding(0)
    $titulo=New-Texto 'Seleccione un proyecto' 'titulo-proyecto' 38;$titulo.Font=$fontTitulo
    $titulo.Location=New-Object Drawing.Point(0,0);$titulo.Dock='None';$titulo.Anchor='Top,Left,Right';$titulo.Size=New-Object Drawing.Size(600,38)
    $rutaLabel=New-Texto '' 'ruta-proyecto' 25;$rutaLabel.Location=New-Object Drawing.Point(1,42);$rutaLabel.Dock='None';$rutaLabel.Anchor='Top,Left,Right';$rutaLabel.Width=800;$rutaLabel.Font=$fontPequena
    $tecnologias=New-Texto 'Abra una carpeta para generar sus diagramas.' 'tecnologias' 27;$tecnologias.Location=New-Object Drawing.Point(1,70);$tecnologias.Dock='None';$tecnologias.Anchor='Top,Left,Right';$tecnologias.Width=800
    $abrir=New-Boton '&Abrir proyecto' 'abrir-proyecto' 146 $true
    $analizar=New-Boton '&Analizar' 'analizar-proyecto' 104
    $abrir.Anchor='Top,Right';$analizar.Anchor='Top,Right'
    $cabecera.Controls.AddRange([Windows.Forms.Control[]]@($titulo,$rutaLabel,$tecnologias,$abrir,$analizar))
    $metricas=New-Object Windows.Forms.TableLayoutPanel;$metricas.Dock='Fill';$metricas.ColumnCount=4;$metricas.RowCount=1;$metricas.Margin=New-Object Windows.Forms.Padding(0,0,0,10)
    $valores=@{};$tarjetas=New-Object Collections.ArrayList
    foreach($par in @(@('componentes','Componentes'),@('dependencias','Dependencias'),@('nodos','Nodos de despliegue'),@('ciclos','Ciclos detectados'))){
        [void]$metricas.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',25)))
        $p=New-Object Windows.Forms.Panel;$p.Dock='Fill';$p.Padding=New-Object Windows.Forms.Padding(16,7,10,5);$p.Margin=New-Object Windows.Forms.Padding(0,0,10,0)
        $v=New-Texto '--' "metrica-$($par[0])" 36;$v.Font=$fontDato
        $t=New-Texto $par[1] "nombre-metrica-$($par[0])" 24;$t.Font=$fontPequena
        $p.Controls.Add($t);$p.Controls.Add($v);$metricas.Controls.Add($p);$valores[$par[0]]=$v;[void]$tarjetas.Add($p)
    }
    $herramientas=New-Object Windows.Forms.FlowLayoutPanel;$herramientas.Dock='Fill';$herramientas.WrapContents=$false;$herramientas.Margin=New-Object Windows.Forms.Padding(0)
    $menos=New-Boton '-' 'zoom-menos' 34;$mas=New-Boton '+' 'zoom-mas' 34
    $cien=New-Boton '100 %' 'zoom-cien' 66;$ajustar=New-Boton 'Ajustar' 'ajustar-diagrama' 80
    $verDetalle=New-Boton 'Detalles' 'ver-detalle' 84
    $formato=New-Object Windows.Forms.ComboBox;$formato.FlatStyle='Flat';$formato.Name='formato-exportacion';$formato.DropDownStyle='DropDownList';$formato.Width=112;$formato.Margin=New-Object Windows.Forms.Padding(18,10,4,4)
    $formato.Items.AddRange([object[]]@('PNG','SVG','Mermaid','Informe MD','Modelo JSON'));$formato.SelectedIndex=0;$formato.AccessibleName='Formato de exportacion'
    $guardar=New-Boton '&Exportar' 'guardar-exportacion' 104 $true
    $ayuda.SetToolTip($guardar,'Exportar el diagrama activo. Ctrl+S abre el dialogo de guardado.')
    $ayuda.SetToolTip($ajustar,'Ajustar el diagrama al espacio disponible. Atajo: F.')
    $ayuda.SetToolTip($menos,'Alejar. Tambien puede usar Ctrl + rueda.');$ayuda.SetToolTip($mas,'Acercar. Tambien puede usar Ctrl + rueda.')
    foreach($c in @($menos,$mas,$cien,$ajustar,$formato,$guardar,$verDetalle)){$herramientas.Controls.Add($c)}
    $zona=New-Object Windows.Forms.SplitContainer;$zona.Name='zona-diagrama';$zona.Dock='Fill';$zona.FixedPanel='Panel2';$zona.SplitterWidth=12
    $zona.Size=New-Object Drawing.Size(1100,600);$zona.Panel1MinSize=300;$zona.Panel2MinSize=220;$zona.SplitterDistance=820;$zona.Margin=New-Object Windows.Forms.Padding(0)
    $tabs=New-Object Windows.Forms.TabControl;$tabs.Name='vistas';$tabs.Dock='Fill';$tabs.DrawMode='OwnerDrawFixed';$tabs.ItemSize=New-Object Drawing.Size(170,36);$tabs.SizeMode='Fixed';$tabs.Padding=New-Object Drawing.Point(12,5)
    $paginas=@();$contenedores=@();$lienzos=@()
    foreach($nombre in @('Componentes','Despliegue')){
        $pagina=New-Object Windows.Forms.TabPage;$pagina.Text=$nombre;$pagina.Padding=New-Object Windows.Forms.Padding(0)
        $cont=New-Object Windows.Forms.Panel;$cont.Name="lienzo-$($paginas.Count)";$cont.Dock='Fill';$cont.AutoScroll=$true
        $imagen=New-Object Windows.Forms.PictureBox;$imagen.Name="imagen-$($paginas.Count)";$imagen.SizeMode='StretchImage';$imagen.Location=New-Object Drawing.Point(0,0);$imagen.Cursor='Hand'
        $cont.Controls.Add($imagen);$pagina.Controls.Add($cont);[void]$tabs.TabPages.Add($pagina)
        $paginas+=,$pagina;$contenedores+=,$cont;$lienzos+=,$imagen
    }
    $zona.Panel1.Controls.Add($tabs)
    $inspector=New-Object Windows.Forms.Panel;$inspector.Name='inspector';$inspector.Dock='Fill';$inspector.Padding=New-Object Windows.Forms.Padding(18)
    $detalleTitulo=New-Texto 'Detalle del elemento' 'detalle-titulo' 40;$detalleTitulo.Font=$fuentes[2]
    $detalle=New-Object Windows.Forms.TextBox;$detalle.Name='detalle-elemento';$detalle.Multiline=$true;$detalle.ReadOnly=$true;$detalle.BorderStyle='None';$detalle.Dock='Fill';$detalle.ScrollBars='Vertical';$detalle.Font=$fontNormal;$detalle.AccessibleName='Informacion del elemento seleccionado'
    $leyenda=New-Object Windows.Forms.FlowLayoutPanel;$leyenda.Name='leyenda';$leyenda.Dock='Bottom';$leyenda.Height=175;$leyenda.FlowDirection='TopDown';$leyenda.WrapContents=$false
    foreach($par in @(@('service','Servicio'),@('database','Datos'),@('library','Biblioteca'),@('interface','Interfaz'),@('test','Pruebas'),@('deployment','Infraestructura'))){
        $l=New-Object Windows.Forms.Label;$l.Text='  '+$par[1];$l.Tag=$par[0];$l.AutoSize=$false;$l.Size=New-Object Drawing.Size(200,24);$l.Font=$fontPequena;$leyenda.Controls.Add($l)
    }
    $inspector.Controls.Add($detalle);$inspector.Controls.Add($detalleTitulo);$inspector.Controls.Add($leyenda);$zona.Panel2.Controls.Add($inspector)
    $pie=New-Object Windows.Forms.StatusStrip;$pie.Dock='Fill';$pie.Name='barra-estado';$pie.SizingGrip=$false
    $lblEstado=New-Object System.Windows.Forms.ToolStripStatusLabel;$lblEstado.Text='Listo. Abra un proyecto.';$lblEstado.Spring=$true;$lblEstado.TextAlign='MiddleLeft'
    $progreso=New-Object Windows.Forms.ToolStripProgressBar;$progreso.Name='progreso';$progreso.Style='Marquee';$progreso.MarqueeAnimationSpeed=25;$progreso.Visible=$false;$progreso.Width=140
    $indicador=New-Object Windows.Forms.ProgressBar;$indicador.Name='progreso';$indicador.Style='Marquee';$indicador.MarqueeAnimationSpeed=25;$indicador.Height=3;$indicador.Dock='Bottom';$indicador.Visible=$false;$cabecera.Controls.Add($indicador)
    [void]$pie.Items.Add($lblEstado);[void]$pie.Items.Add($progreso)
    $principal.Controls.Add($cabecera,0,0);$principal.Controls.Add($metricas,0,1);$principal.Controls.Add($herramientas,0,2);$principal.Controls.Add($zona,0,3);$principal.Controls.Add($pie,0,4)
    $raiz.Controls.Add($lateral,0,0);$raiz.Controls.Add($principal,1,0);$form.Controls.Add($raiz)
    $timer=New-Object Windows.Forms.Timer;$timer.Interval=100
    $acciones=@{}
    $notificar={param([string]$Texto,[bool]$EsError=$false)
        $lblEstado.Text=$Texto;$lblEstado.ForeColor=if($EsError){$estado.Colores.Error}else{$estado.Colores.Secundario}
    }.GetNewClosure()
    $refrescarLista={
        $estado.Actualizando=$true
        try{
            $lista.BeginUpdate();$lista.Items.Clear()
            $elementos=@();if($estado.Modelo){$elementos=if($tabs.SelectedIndex -eq 0){@($estado.Modelo.Componentes)}else{@($estado.Despliegue.Nodos)}}
            $q=$buscar.Text.Trim()
            foreach($elemento in ($elementos | Sort-Object Nombre)){
                $tipo=if($elemento.PSObject.Properties['Estereotipo']){$elemento.Estereotipo}else{$elemento.Tipo}
                if(-not $q -or ("$($elemento.Nombre) $($elemento.Id) $tipo").IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0){[void]$lista.Items.Add($elemento)}
            }
        }finally{$lista.EndUpdate();$estado.Actualizando=$false}
    }.GetNewClosure()
    $seleccionar={param([string]$Id)
        if(-not $estado.Modelo){return}
        $estado.Seleccion=$Id
        $elementos=if($tabs.SelectedIndex -eq 0){@($estado.Modelo.Componentes)}else{@($estado.Despliegue.Nodos)}
        $e=$elementos | Where-Object Id -EQ $Id | Select-Object -First 1
        if(-not $e){return}
        $texto=New-Object Text.StringBuilder
        [void]$texto.AppendLine($e.Nombre);[void]$texto.AppendLine($e.Id);[void]$texto.AppendLine('')
        if($tabs.SelectedIndex -eq 0){
            [void]$texto.AppendLine("Tipo: $($e.Estereotipo)");[void]$texto.AppendLine("Lenguaje: $($e.Lenguaje)");[void]$texto.AppendLine("Archivos: $($e.Archivos)");[void]$texto.AppendLine("Lineas: $($e.Lineas)")
            [void]$texto.AppendLine('');[void]$texto.AppendLine('Depende de')
            $deps=@($estado.Modelo.Dependencias | Where-Object Origen -EQ $Id)
            if($deps.Count -eq 0){[void]$texto.AppendLine('Sin dependencias internas detectadas.')}
            foreach($dep in $deps){$dest=$estado.Modelo.Componentes | Where-Object Id -EQ $dep.Destino | Select-Object -First 1;[void]$texto.AppendLine("$($dest.Nombre)`r`n  $($dep.Detalle)")}
            [void]$texto.AppendLine('');[void]$texto.AppendLine('Archivos del componente')
            foreach($p in ($e.RutasArchivo | Select-Object -First 12)){[void]$texto.AppendLine([IO.Path]::GetFileName($p))}
        }else{
            [void]$texto.AppendLine("Tipo: $($e.Tipo)");[void]$texto.AppendLine("Entorno: $($e.So)");[void]$texto.AppendLine("Puertos: $(if($e.Puertos.Count){$e.Puertos -join ', '}else{'No identificados'})")
            [void]$texto.AppendLine('');[void]$texto.AppendLine($e.Detalle);[void]$texto.AppendLine('');[void]$texto.AppendLine(($e.Artefactos -join "`r`n"))
        }
        $detalle.Text=$texto.ToString()
        $ayuda.SetToolTip($lista,$detalle.Text)
        foreach($pb in $lienzos){$pb.Invalidate()}
        for($i=0;$i -lt $lista.Items.Count;$i++){if($lista.Items[$i].Id -eq $Id -and $lista.SelectedIndex -ne $i){$estado.Actualizando=$true;$lista.SelectedIndex=$i;$estado.Actualizando=$false;break}}
    }.GetNewClosure()
    $zoomAccion={param($Valor)
        if(-not $estado.Modelo){return}
        $idx=$tabs.SelectedIndex;$original=$estado.Imagenes[$idx];$cont=$contenedores[$idx];$pb=$lienzos[$idx]
        if(-not $original){return}
        $factor=if([string]$Valor -eq 'ajustar'){
            [Math]::Min(1.25,[Math]::Min([Math]::Max(100,$cont.ClientSize.Width-24)/$original.Width,[Math]::Max(100,$cont.ClientSize.Height-24)/$original.Height))
        }else{[double]$Valor}
        $estado.Zoom=[Math]::Max(0.05,[Math]::Min(3.0,$factor))
        $pb.Size=New-Object Drawing.Size([Math]::Max(1,[int]($original.Width*$estado.Zoom)),[Math]::Max(1,[int]($original.Height*$estado.Zoom)))
        $pb.Location=New-Object Drawing.Point([Math]::Max(0,[int](($cont.ClientSize.Width-$pb.Width)/2)),0)
        $cien.Text=('{0} %' -f [Math]::Round($estado.Zoom*100));$pb.Invalidate()
    }.GetNewClosure()
    $renderizar={
        if(-not $estado.Modelo){return}
        & $fnTema $estado.Tema
        foreach($pb in $lienzos){$pb.Image=$null}
        foreach($imagen in $estado.Imagenes.Values){$imagen.Dispose()};$estado.Imagenes.Clear()
        $estado.Imagenes[0]=& $fnDibujarComponentes -Modelo $estado.Modelo -Layout $estado.Layouts[0]
        $estado.Imagenes[1]=& $fnDibujarDespliegue -Modelo $estado.Modelo -Despliegue $estado.Despliegue -Layout $estado.Layouts[1]
        $lienzos[0].Image=$estado.Imagenes[0];$lienzos[1].Image=$estado.Imagenes[1]
        & $refrescarLista;& $zoomAccion 'ajustar'
    }.GetNewClosure()
    $aplicarTema={param([string]$Nom)
        $estado.Tema=$Nom;$paleta=& $fnPaleta $Nom;$col=@{}
        foreach($k in $paleta.Keys){$col[$k]=[Drawing.ColorTranslator]::FromHtml($paleta[$k])};$estado.Colores=$col
        $form.BackColor=$col.Fondo;$principal.BackColor=$col.Fondo;$lateral.BackColor=$col.Superficie;$inspector.BackColor=$col.Superficie
        foreach($t in $tarjetas){$t.BackColor=$col.Superficie;foreach($c in $t.Controls){$c.ForeColor=if($c.Name.StartsWith('metrica-')){$col.Texto}else{$col.Secundario}}}
        foreach($c in @($marca,$nombreLateral,$rotuloExplorar,$detalleTitulo,$titulo)){$c.ForeColor=$col.Texto}
        foreach($c in @($edicion,$rotuloProyecto,$acerca,$rutaLabel,$tecnologias)){$c.ForeColor=$col.Secundario}
        foreach($c in @($buscar,$lista,$detalle,$formato)){$c.BackColor=$col.Superficie;$c.ForeColor=$col.Texto}
        foreach($p in $paginas){$p.BackColor=$col.Lienzo};foreach($p in $contenedores){$p.BackColor=$col.Lienzo};foreach($p in $lienzos){$p.BackColor=$col.Lienzo}
        $zona.BackColor=$col.Fondo;$tabs.BackColor=$col.Lienzo;$pie.BackColor=$col.Fondo
        foreach($b in $botones){
            $b.BackColor=if($b.Tag.Primario){$col.Accent}else{$col.Superficie};$b.ForeColor=if($b.Tag.Primario){$col.SurAccent}else{$col.Texto}
            $b.FlatAppearance.BorderColor=if($b.Tag.Primario){$col.Accent}else{$col.Borde}
            $b.FlatAppearance.MouseOverBackColor=if($b.Tag.Primario){$col.Accent}else{$col.Survol}
            $b.FlatAppearance.MouseDownBackColor=if($b.Tag.Primario){$col.Accent}else{$col.Selection}
        }
        $tema.Text=if($Nom -eq 'Claro'){'Tema oscuro'}else{'Tema claro'}
        foreach($l in $leyenda.Controls){$l.ForeColor=[Drawing.ColorTranslator]::FromHtml($paleta[$l.Tag])}
        & $notificar 'Listo. Ctrl + rueda para ampliar; seleccione un elemento para ver sus detalles.'
        & $renderizar;$tabs.Invalidate();$lista.Invalidate()
    }.GetNewClosure()
    $aplicarModelo={param($Resultado)
        $estado.Modelo=$Resultado.Modelo;$estado.Despliegue=$Resultado.Despliegue;$estado.DuracionMs=$Resultado.DuracionMs
        $estado.Layouts[0]=& $fnLayoutComp -Modelo $estado.Modelo
        $estado.Layouts[1]=& $fnLayoutDesp -Modelo $estado.Modelo -Despliegue $estado.Despliegue
        $estado.Seleccion='';$estado.Error='';$estado.Ruta=$estado.Modelo.Ruta
        $titulo.Text=$estado.Modelo.Nombre;$form.Text="DespliegaUML - Estudio 2 - $($estado.Modelo.Nombre)";$nombreLateral.Text=$estado.Modelo.Nombre
        $rutaLabel.Text=$estado.Modelo.Ruta;$ayuda.SetToolTip($rutaLabel,$estado.Modelo.Ruta)
        $tecnologias.Text=if($estado.Modelo.Tipos.Count){'Tecnologias: '+($estado.Modelo.Tipos -join ', ')}else{'Sin tecnologia identificada'}
        $valores.componentes.Text=[string]$estado.Modelo.Componentes.Count;$valores.dependencias.Text=[string]$estado.Modelo.Dependencias.Count
        $valores.nodos.Text=[string]$estado.Despliegue.Nodos.Count;$valores.ciclos.Text=[string]$estado.Modelo.Ciclos.Count
        $detalle.Text="Seleccione una tarjeta del diagrama o un elemento del explorador.`r`n`r`nLos nodos de despliegue son inferencias del codigo."
        & $renderizar
        $mensaje="$($estado.Modelo.TotalArchivos) archivos / $($estado.Modelo.TotalLineas) lineas"
        if($null -ne $estado.DuracionMs){$mensaje+=" / $($estado.DuracionMs) ms"}
        if($estado.Advertencias.Count){$mensaje+=" / $($estado.Advertencias.Count) advertencias: $($estado.Advertencias[0])"}
        if($estado.Modelo.Ciclos.Count){$mensaje+=" / Ciclos: $($estado.Modelo.Ciclos -join '; ')"}
        & $notificar $mensaje
    }.GetNewClosure()
    $ocupar={param([bool]$Activo)
        $estado.Ocupado=$Activo;$progreso.Visible=$Activo;$indicador.Visible=$Activo
        foreach($b in @($abrir,$analizar,$guardar)){$b.Enabled=-not $Activo}
        if(-not $Activo){$guardar.Enabled=$null -ne $estado.Modelo}
    }.GetNewClosure()
    $cargar={param([string]$Ruta,[string]$BaseDatos=$estado.Historial,[bool]$Omitir=$estado.SinHistorial)
        if($estado.Ocupado){return}
        $estado.Error='';$estado.Advertencias=@();& $ocupar $true;& $notificar 'Analizando proyecto. Puede seguir consultando el diagrama anterior.'
        $nom=''
        if(-not $estado.Modelo){$nom=$NombreProyecto}
        elseif($Ruta -eq $estado.Ruta){$nom=$estado.Modelo.Nombre}
        try{$estado.Trabajo=& $fnTrabajo -Ruta $Ruta -DirectorioLib $directorioLib -Historial $BaseDatos -SinHistorial $Omitir -Nombre $nom;$timer.Start()}
        catch{$estado.Error=$_.Exception.Message;& $ocupar $false;& $notificar ("No se pudo iniciar el analisis: $($estado.Error)") $true}
    }.GetNewClosure()
    $exportarActivo={param([string]$Formato,[string]$RutaArchivo)
        if($estado.Ocupado){throw 'Espere a que termine el analisis antes de exportar.'}
        if(-not $estado.Modelo){throw 'Abra un proyecto antes de exportar.'}
        $padre=Split-Path ([IO.Path]::GetFullPath($RutaArchivo)) -Parent;[void][IO.Directory]::CreateDirectory($padre)
        & $fnTema $estado.Tema
        $esDespliegue=$tabs.SelectedIndex -eq 1
        switch($Formato){
            'png'{
                $bmp=$null
                try{if($esDespliegue){$bmp=& $fnDibujarDespliegue -Modelo $estado.Modelo -Despliegue $estado.Despliegue -Layout $estado.Layouts[1]}else{$bmp=& $fnDibujarComponentes -Modelo $estado.Modelo -Layout $estado.Layouts[0]};[void](& $fnExportarPng -Bitmap $bmp -RutaArchivo $RutaArchivo)}finally{if($bmp){$bmp.Dispose()}}
            }
            'svg'{if($esDespliegue){[void](& $fnSvgDespliegue -Modelo $estado.Modelo -Despliegue $estado.Despliegue -Layout $estado.Layouts[1] -RutaArchivo $RutaArchivo)}else{[void](& $fnExportarSvg -Modelo $estado.Modelo -Layout $estado.Layouts[0] -RutaArchivo $RutaArchivo)}}
            'md'{ $texto=& $fnInforme -Modelo $estado.Modelo -Despliegue $estado.Despliegue;[IO.File]::WriteAllText([IO.Path]::GetFullPath($RutaArchivo),$texto,(New-Object Text.UTF8Encoding($true))) }
            'mermaid'{ $texto=if($esDespliegue){& $fnMermaidDespliegue -Despliegue $estado.Despliegue}else{& $fnMermaid -Modelo $estado.Modelo};[IO.File]::WriteAllText([IO.Path]::GetFullPath($RutaArchivo),$texto,(New-Object Text.UTF8Encoding($true))) }
            'json'{ $estado.Modelo | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $RutaArchivo -Encoding UTF8 }
            default{throw 'Formato de exportacion no admitido.'}
        }
        & $notificar ("Guardado: $RutaArchivo")
    }.GetNewClosure()
    $acciones.Exportar=$exportarActivo;$acciones.CargarProyecto=$cargar;$acciones.CambiarTema=$aplicarTema;$acciones.Seleccionar=$seleccionar;$acciones.Zoom=$zoomAccion
    $acciones.Estado=$estado;$acciones.Version='2.0-local';$acciones.RutaInterfaz=Join-Path $directorioLib 'Ventana.ps1';$form.Tag=$acciones
    $timer.Add_Tick({
        if(-not $estado.Trabajo -or -not $estado.Trabajo.Handle.IsCompleted){return}
        $timer.Stop();$trabajo=$estado.Trabajo
        try{
            $resultado=@($trabajo.PowerShell.EndInvoke($trabajo.Handle))
            if($trabajo.PowerShell.Streams.Error.Count){throw $trabajo.PowerShell.Streams.Error[0].Exception.Message}
            if($resultado.Count -ne 1){throw 'El motor no devolvio un resultado completo.'}
            $estado.Advertencias=@($trabajo.PowerShell.Streams.Warning | ForEach-Object {$_.Message})
            & $aplicarModelo $resultado[0]
        }catch{$estado.Error=$_.Exception.Message;& $notificar ("No se pudo analizar. $($estado.Error)") $true}
        finally{$trabajo.PowerShell.Dispose();$estado.Trabajo=$null;& $ocupar $false}
    }.GetNewClosure())
    $guardar.Add_Click({
        if(-not $estado.Modelo){return}
        $formatos=@('png','svg','mermaid','md','json');$extensiones=@('png','svg','mmd','md','json');$idx=$formato.SelectedIndex
        $s=New-Object Windows.Forms.SaveFileDialog;$s.Filter="$($formato.Text) (*.$($extensiones[$idx]))|*.$($extensiones[$idx])";$s.DefaultExt=$extensiones[$idx];$s.AddExtension=$true
        $nombreSeguro=([regex]::Replace($estado.Modelo.Nombre,'[^\p{L}\p{Nd}._-]','_')).Trim('.')
        $vista=if($tabs.SelectedIndex -eq 0){'componentes'}else{'despliegue'};$s.FileName="$nombreSeguro-$vista.$($extensiones[$idx])"
        try{if($s.ShowDialog($form) -eq 'OK'){& $exportarActivo $formatos[$idx] $s.FileName}}catch{& $notificar ("No se pudo guardar: $($_.Exception.Message)") $true}finally{$s.Dispose()}
    }.GetNewClosure())
    $abrir.Add_Click({
        $s=New-Object Windows.Forms.FolderBrowserDialog;$s.Description='Seleccione la carpeta del proyecto';$s.ShowNewFolderButton=$false
        if($estado.Ruta -and (Test-Path -LiteralPath $estado.Ruta -PathType Container)){$s.SelectedPath=$estado.Ruta}
        try{if($s.ShowDialog($form) -eq 'OK'){& $cargar $s.SelectedPath $estado.Historial $estado.SinHistorial}}finally{$s.Dispose()}
    }.GetNewClosure())
    $analizar.Add_Click({if($estado.Ruta){& $cargar $estado.Ruta $estado.Historial $estado.SinHistorial}else{$abrir.PerformClick()}}.GetNewClosure())
    $tema.Add_Click({$nom=if($estado.Tema -eq 'Claro'){'Oscuro'}else{'Claro'};& $aplicarTema $nom}.GetNewClosure())
    $menos.Add_Click({& $zoomAccion ($estado.Zoom/1.2)}.GetNewClosure());$mas.Add_Click({& $zoomAccion ($estado.Zoom*1.2)}.GetNewClosure())
    $cien.Add_Click({& $zoomAccion 1.0}.GetNewClosure());$ajustar.Add_Click({& $zoomAccion 'ajustar'}.GetNewClosure())
    $verDetalle.Add_Click({$zona.Panel2Collapsed=-not $zona.Panel2Collapsed;& $zoomAccion 'ajustar'}.GetNewClosure())
    $buscar.Add_TextChanged({& $refrescarLista}.GetNewClosure())
    $lista.Add_SelectedIndexChanged({if(-not $estado.Actualizando -and $lista.SelectedItem){& $seleccionar $lista.SelectedItem.Id}}.GetNewClosure())
    $lista.Add_DrawItem({param($s,$e)
        if($e.Index -lt 0){return}
        $sel=($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
        $b=New-Object Drawing.SolidBrush($(if($sel){$estado.Colores.Selection}else{$estado.Colores.Superficie}))
        try{$e.Graphics.FillRectangle($b,$e.Bounds)}finally{$b.Dispose()}
        $item=$s.Items[$e.Index];$texte="$($item.Id)   $($item.Nombre)"
        [Windows.Forms.TextRenderer]::DrawText($e.Graphics,$texte,$s.Font,$e.Bounds,$estado.Colores.Texto,([Windows.Forms.TextFormatFlags]::VerticalCenter -bor [Windows.Forms.TextFormatFlags]::EndEllipsis -bor [Windows.Forms.TextFormatFlags]::Left))
        $e.DrawFocusRectangle()
    }.GetNewClosure())
    $tabs.Add_DrawItem({param($s,$e)
        $r=$s.GetTabRect($e.Index);$sel=$s.SelectedIndex -eq $e.Index
        $b=New-Object Drawing.SolidBrush($(if($sel){$estado.Colores.Superficie}else{$estado.Colores.Fondo}))
        try{$e.Graphics.FillRectangle($b,$r)}finally{$b.Dispose()}
        if($sel){$b=New-Object Drawing.SolidBrush($estado.Colores.Accent);try{$e.Graphics.FillRectangle($b,(New-Object System.Drawing.Rectangle($r.X, ($r.Bottom - 3), $r.Width, 3)))}finally{$b.Dispose()}}
        $rf=New-Object System.Drawing.RectangleF([float]$r.X,[float]$r.Y,[float]$r.Width,[float]$r.Height)
        $fmt=New-Object Drawing.StringFormat;$fmt.Alignment='Center';$fmt.LineAlignment='Center'
        $b=New-Object Drawing.SolidBrush($estado.Colores.Texto)
        try{$e.Graphics.DrawString($s.TabPages[$e.Index].Text,$fontNormal,$b,$rf,$fmt)}finally{$b.Dispose();$fmt.Dispose()}
    }.GetNewClosure())
    $tabs.Add_SelectedIndexChanged({$estado.Seleccion='';$detalle.Text='Seleccione un elemento para consultar su informacion.';& $refrescarLista;& $zoomAccion 'ajustar'}.GetNewClosure())
    $tabs.Add_SelectedIndexChanged({
        $tipos=if($tabs.SelectedIndex -eq 0){@(@('service','Servicio'),@('database','Datos'),@('library','Biblioteca'),@('interface','Interfaz'),@('test','Pruebas'),@('deployment','Infraestructura'))}else{@(@('device','Dispositivo'),@('container','Contenedor'),@('executionEnvironment','Entorno de ejecucion'),@('cloudRegion','Nube'))}
        for($i=0;$i -lt $leyenda.Controls.Count;$i++){
            $l=$leyenda.Controls[$i];$l.Visible=$i -lt $tipos.Count
            if($i -lt $tipos.Count){$l.Tag=$tipos[$i][0];$l.Text='  '+$tipos[$i][1];$l.ForeColor=$estado.Colores[$l.Tag]}
        }
    }.GetNewClosure())
    $drag = @{ activo=$false; x=0; y=0; inicioX=0; inicioY=0; movido=$false }
    foreach($pb in $lienzos){
        $pb.Add_MouseDown({param($s,$e)
            if($e.Button -eq 'Left'){$p=[Windows.Forms.Control]::MousePosition;$drag.activo=$true;$drag.x=$p.X;$drag.y=$p.Y;$drag.inicioX=$p.X;$drag.inicioY=$p.Y;$drag.movido=$false;$s.Capture=$true}
        }.GetNewClosure())
        $pb.Add_MouseMove({param($s,$e)
            if($drag.activo){$p=[Windows.Forms.Control]::MousePosition;$dx=$p.X-$drag.x;$dy=$p.Y-$drag.y
                if([Math]::Abs($p.X-$drag.inicioX)+[Math]::Abs($p.Y-$drag.inicioY) -gt 4){$drag.movido=$true}
                $cont=$s.Parent;$cont.AutoScrollPosition=New-Object Drawing.Point(([Math]::Abs($cont.AutoScrollPosition.X)-$dx),([Math]::Abs($cont.AutoScrollPosition.Y)-$dy));$drag.x=$p.X;$drag.y=$p.Y
            }
        }.GetNewClosure())
        $pb.Add_MouseUp({param($s,$e)
            $drag.activo=$false;$s.Capture=$false
            if(-not $drag.movido -and $estado.Modelo){$idx=$tabs.SelectedIndex;$x=$e.X/$estado.Zoom;$y=$e.Y/$estado.Zoom
                foreach($id in $estado.Layouts[$idx].Cajas.Keys){$c=$estado.Layouts[$idx].Cajas[$id];if($x -ge $c.X -and $x -le $c.X+$c.Ancho -and $y -ge $c.Y -and $y -le $c.Y+$c.Alto){& $seleccionar $id;break}}
            }
        }.GetNewClosure())
        $pb.Add_MouseWheel({param($s,$e)if([Windows.Forms.Control]::ModifierKeys -band [Windows.Forms.Keys]::Control){$f=if($e.Delta -gt 0){1.15}else{1/1.15};& $zoomAccion ($estado.Zoom*$f)}}.GetNewClosure())
        $pb.Add_Paint({param($s,$e)
            if($estado.Modelo -and $estado.Seleccion -and $estado.Layouts[$tabs.SelectedIndex].Cajas.ContainsKey($estado.Seleccion)){
                $c=$estado.Layouts[$tabs.SelectedIndex].Cajas[$estado.Seleccion];$z=$estado.Zoom;$pen=New-Object Drawing.Pen($estado.Colores.Accent,3)
                try{$e.Graphics.DrawRectangle($pen,[int]($c.X*$z-3),[int]($c.Y*$z-3),[int]($c.Ancho*$z+6),[int]($c.Alto*$z+6))}finally{$pen.Dispose()}
            }
        }.GetNewClosure())
    }
    $reubicar={
        $abrir.Location=New-Object Drawing.Point(($cabecera.ClientSize.Width-262),4);$analizar.Location=New-Object Drawing.Point(($cabecera.ClientSize.Width-108),4)
        $titulo.Width=[Math]::Max(200,$cabecera.ClientSize.Width-278);$rutaLabel.Width=$cabecera.ClientSize.Width-8;$tecnologias.Width=$cabecera.ClientSize.Width-8
        $zona.Panel2Collapsed=$form.ClientSize.Width -lt 1320
        if(-not $zona.Panel2Collapsed){$zona.SplitterDistance=[Math]::Max($zona.Panel1MinSize,$zona.ClientSize.Width-268)}
    }.GetNewClosure()
    $cabecera.Add_Resize($reubicar);$form.Add_Resize({& $reubicar}.GetNewClosure())
    $form.Add_Shown({& $reubicar;& $refrescarLista;& $zoomAccion 'ajustar';if($RutaInicial -and -not $estado.Modelo){& $cargar $RutaInicial $estado.Historial $estado.SinHistorial}}.GetNewClosure())
    $form.Add_KeyDown({param($s,$e)
        if($e.Control -and $e.KeyCode -eq 'S'){$guardar.PerformClick();$e.SuppressKeyPress=$true}
        elseif($e.Control -and $e.KeyCode -eq 'O'){$abrir.PerformClick();$e.SuppressKeyPress=$true}
        elseif($e.KeyCode -eq 'F' -and -not $buscar.Focused){& $zoomAccion 'ajustar';$e.SuppressKeyPress=$true}
        elseif($e.KeyCode -eq 'Escape'){$s.Close()}
    }.GetNewClosure())
    $form.Add_FormClosing({
        $estado.Cerrando=$true;$timer.Stop()
        if($estado.Trabajo){try{$estado.Trabajo.PowerShell.Stop()}finally{$estado.Trabajo.PowerShell.Dispose();$estado.Trabajo=$null}}
    }.GetNewClosure())
    $form.Add_FormClosed({
        $timer.Dispose();$ayuda.Dispose();foreach($pb in $lienzos){$pb.Image=$null};foreach($im in $estado.Imagenes.Values){$im.Dispose()};$estado.Imagenes.Clear()
        foreach($f in $fuentes){$f.Dispose()}
    }.GetNewClosure())
    & $aplicarTema 'Claro'
    if($Modelo){& $aplicarModelo ([pscustomobject]@{Modelo=$Modelo;Despliegue=$Despliegue;DuracionMs=$null})}
    $guardar.Enabled=$null -ne $Modelo
    return $form
}


