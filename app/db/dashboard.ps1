# Dashboard autonomo calculado desde historial SQLite; cero datos simulados.
param([string]$Salida='doc/dashboard.html',[string]$BaseDatos,[string]$Datos)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib/Persistencia.ps1')
if ($Datos) { throw 'El JSON historico de demostracion ya no es una fuente de uso real. Indique -BaseDatos con un historial SQLite.' }
if (-not $BaseDatos) { $BaseDatos=Get-RutaHistorial }
function ConvertTo-HtmlText([object]$Valor) { return [Net.WebUtility]::HtmlEncode([string]$Valor) }
$r=[pscustomobject]@{analisis=0;proyectos=0;componentes=0;nodos=0;duracion=0;errores=0;completados=0;en_curso=0}
$historial=@(); $lenguajes=@(); $fechas=@()
if (Test-Path -LiteralPath $BaseDatos -PathType Leaf) {
    $v=@(Invoke-HistorialSql $BaseDatos 'PRAGMA user_version;')
    if ($v[0].user_version -ne '1') { throw 'Version de historial no compatible.' }
    $r=@(Invoke-HistorialSql $BaseDatos @"
SELECT count(*) analisis,count(DISTINCT id_proyecto) proyectos,
coalesce(sum(total_componentes),0) componentes,coalesce(sum(total_nodos),0) nodos,
coalesce(round(avg(CASE WHEN estado='completado' THEN duracion_ms END)),0) duracion,
coalesce(sum(estado='error'),0) errores,coalesce(sum(estado='completado'),0) completados,
coalesce(sum(estado='en_curso'),0) en_curso FROM analisis;
"@)[0]
    $historial=@(Invoke-HistorialSql $BaseDatos 'SELECT a.*,p.nombre FROM analisis a JOIN proyecto p USING(id_proyecto) ORDER BY ejecutado_en DESC LIMIT 100;')
    $lenguajes=@(Invoke-HistorialSql $BaseDatos 'SELECT l.nombre,count(DISTINCT c.id_analisis) analisis,count(*) componentes FROM lenguaje l JOIN componente c USING(id_lenguaje) GROUP BY l.nombre ORDER BY componentes DESC;')
    $fechas=@(Invoke-HistorialSql $BaseDatos "SELECT substr(ejecutado_en,1,10) fecha,count(*) analisis,sum(estado='error') errores FROM analisis GROUP BY fecha ORDER BY fecha DESC;")
}
$tarjetas=''
foreach ($par in @(@('analisis','Analisis ejecutados'),@('proyectos','Proyectos distintos'),@('componentes','Componentes identificados'),@('nodos','Nodos inferidos'),@('duracion','Duracion media (ms)'),@('errores','Analisis con error'))) {
    $tarjetas+='<article class="kpi"><div class="valor" data-metrica="{0}">{1}</div><div class="etiqueta">{2}</div></article>' -f $par[0],(ConvertTo-HtmlText $r.($par[0])),$par[1]
}
$filas=foreach($a in $historial) {
    '<tr><td><strong>{0}</strong><small>{1}</small></td><td><span class="estado {2}">{2}</span></td><td>{3}</td><td>{4}</td><td>{5} ms</td><td>{6}</td></tr>' -f (ConvertTo-HtmlText $a.nombre),(ConvertTo-HtmlText $a.ejecutado_en),(ConvertTo-HtmlText $a.estado),(ConvertTo-HtmlText $a.total_componentes),(ConvertTo-HtmlText $a.total_nodos),(ConvertTo-HtmlText $a.duracion_ms),(ConvertTo-HtmlText $a.error_tipo)
}
$filasLeng=foreach($l in $lenguajes) { '<tr><td>{0}</td><td>{1}</td><td>{2}</td></tr>' -f (ConvertTo-HtmlText $l.nombre),(ConvertTo-HtmlText $l.analisis),(ConvertTo-HtmlText $l.componentes) }
$filasFecha=foreach($f in $fechas) { '<tr><td>{0}</td><td>{1}</td><td>{2}</td></tr>' -f (ConvertTo-HtmlText $f.fecha),(ConvertTo-HtmlText $f.analisis),(ConvertTo-HtmlText $f.errores) }
$vacio=if([int]$r.analisis -eq 0){'<p class="vacio">Sin analisis registrados. Ejecute DespliegaUML sobre una carpeta para iniciar el historial.</p>'}else{''}
$generado=[DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss')
$html=@"
<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>DespliegaUML | Historial de uso</title>
<style>
:root{color-scheme:dark;--f:#10171e;--p:#18232e;--b:#2c3d4e;--t:#ecf2f5;--s:#a4b5c3;--a:#76d4c0}*{box-sizing:border-box}body{margin:0;background:var(--f);color:var(--t);font:15px/1.6 'Segoe UI',Arial,sans-serif}.wrap{max-width:1240px;margin:auto;padding:40px 30px}header{display:flex;justify-content:space-between;gap:20px;align-items:end;border-bottom:1px solid var(--b);padding-bottom:24px}h1{font-size:32px;letter-spacing:-1px;margin:4px 0}h2{font-size:19px;margin:30px 0 12px}.marca{font-size:12px;letter-spacing:2px;text-transform:uppercase;color:var(--a)}.sub,small{color:var(--s)}.estado{font-size:12px;border:1px solid var(--b);padding:4px 9px;border-radius:20px}.completado{color:var(--a)}.error{color:#ffb3aa}.kpis{display:grid;grid-template-columns:repeat(3,1fr);gap:14px;margin:25px 0}.kpi{padding:20px 24px;background:var(--p);border:1px solid var(--b);border-radius:8px}.valor{font-size:35px;font-weight:600;line-height:1.3}.etiqueta{color:var(--s);font-size:13px}.nota{color:var(--s);border-left:3px solid var(--a);padding:10px 18px;background:#142029}.columnas{display:grid;grid-template-columns:1fr 1fr;gap:24px}table{width:100%;border-collapse:collapse;background:var(--p);font-size:13px}th{text-align:left;color:var(--s);font-weight:500;background:#1d2c39}td,th{padding:12px 15px;border-bottom:1px solid var(--b)}td small{display:block;font-size:11px}input{background:var(--p);border:1px solid var(--b);color:var(--t);padding:10px 12px;border-radius:5px;width:280px;margin-bottom:12px}.tabla{overflow:auto}.vacio{padding:22px;border:1px dashed var(--b)}footer{margin-top:30px;border-top:1px solid var(--b);padding-top:18px;color:var(--s);font-size:12px}@media(max-width:800px){.kpis{grid-template-columns:repeat(2,1fr)}.columnas{grid-template-columns:1fr}header{display:block}.wrap{padding:22px 16px}}
</style></head><body><main class="wrap"><header><div><div class="marca">DespliegaUML / SI-784</div><h1>Historial de uso</h1><div class="sub">Analisis locales y resultados del motor</div></div><div class="estado">Datos registrados · UTC</div></header>
<section class="kpis" aria-label="Metricas de uso">$tarjetas</section>
<p class="nota">Fuente: historial SQLite local. $(ConvertTo-HtmlText $r.completados) completados; $(ConvertTo-HtmlText $r.en_curso) en curso. Los nodos son inferencias del codigo. No se recopilan cuentas, correos, contenido del proyecto ni sus rutas absolutas. Las cifras no son datos de demostracion.</p>
$vacio
<h2>Ultimos analisis</h2><label for="buscar" class="sub">Filtrar por proyecto o estado</label><br><input id="buscar" type="search" placeholder="Nombre del proyecto"><div class="tabla"><table id="historial"><thead><tr><th>Proyecto / fecha UTC</th><th>Estado</th><th>Componentes</th><th>Nodos</th><th>Duracion</th><th>Error (tipo)</th></tr></thead><tbody>$($filas -join '')</tbody></table></div>
<div class="columnas"><section><h2>Lenguajes observados</h2><table><thead><tr><th>Lenguaje</th><th>Analisis</th><th>Componentes</th></tr></thead><tbody>$($filasLeng -join '')</tbody></table></section><section><h2>Actividad por fecha UTC</h2><table><thead><tr><th>Fecha</th><th>Analisis</th><th>Errores</th></tr></thead><tbody>$($filasFecha -join '')</tbody></table></section></div>
<footer>Generado: $generado UTC. Historial visible: hasta 100 ejecuciones; los totales incluyen todo el historial. Actualice este archivo ejecutando app/db/dashboard.ps1.</footer>
</main><script>document.getElementById('buscar').addEventListener('input',function(){const q=this.value.toLocaleLowerCase();document.querySelectorAll('#historial tbody tr').forEach(r=>{r.hidden=!r.textContent.toLocaleLowerCase().includes(q)})});</script></body></html>
"@
$ruta=[IO.Path]::GetFullPath($Salida)
New-Item -ItemType Directory -Force -Path (Split-Path $ruta -Parent) | Out-Null
[IO.File]::WriteAllText($ruta,$html,(New-Object Text.UTF8Encoding($true)))
Write-Host "Dashboard: $Salida | Analisis=$($r.analisis) | Errores=$($r.errores)"

