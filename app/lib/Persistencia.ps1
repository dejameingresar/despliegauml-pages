# SQLite local mediante winsqlite3, incluido en Windows 10/11.
Set-StrictMode -Version Latest
$script:EsquemaHistorial = Join-Path (Split-Path $PSScriptRoot -Parent) 'db/esquema.sql'
function Initialize-SqliteInterop {
    if ('Despliega.Sqlite' -as [type]) { return }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'Historial requiere Windows 10/11; use -SinHistorial en otros sistemas.' }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
namespace Despliega {
 public static class Sqlite {
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int Callback(IntPtr arg,int count,IntPtr values,IntPtr names);
  [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open_v2(byte[] file,out IntPtr db,int flags,IntPtr vfs);
  [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_exec(IntPtr db,byte[] sql,Callback cb,IntPtr arg,out IntPtr error);
  [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close(IntPtr db);
  [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern void sqlite3_free(IntPtr p);
  [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_busy_timeout(IntPtr db,int ms);
  static byte[] Utf8(string s) { return Encoding.UTF8.GetBytes(s+"\0"); }
  static string Read(IntPtr p) {
   if(p==IntPtr.Zero) return null;
   int n=0; while(Marshal.ReadByte(p,n)!=0) n++;
   byte[] b=new byte[n]; Marshal.Copy(p,b,0,n); return Encoding.UTF8.GetString(b);
  }
  public static Dictionary<string,string>[] Query(string path,string sql) {
   IntPtr db=IntPtr.Zero; var rows=new List<Dictionary<string,string>>();
   try {
    if(sqlite3_open_v2(Utf8(path),out db,6,IntPtr.Zero)!=0) throw new Exception("No se pudo abrir SQLite.");
    sqlite3_busy_timeout(db,10000);
    Callback callback=(arg,count,values,names)=> {
     var row=new Dictionary<string,string>();
     for(int i=0;i<count;i++) row.Add(Read(Marshal.ReadIntPtr(names,i*IntPtr.Size)),Read(Marshal.ReadIntPtr(values,i*IntPtr.Size)));
     rows.Add(row); return 0;
    };
    IntPtr error;
    int code=sqlite3_exec(db,Utf8("PRAGMA foreign_keys=ON; "+sql),callback,IntPtr.Zero,out error);
    if(code!=0) { string message=Read(error); sqlite3_free(error); throw new Exception("SQLite: "+message); }
    GC.KeepAlive(callback); return rows.ToArray();
   } finally { if(db!=IntPtr.Zero) sqlite3_close(db); }
  }
 }
}
'@
}
function Invoke-HistorialSql {
    # Solo SQL interno; integridad referencial en cada conexion.
    param([string]$BaseDatos, [string]$Sql)
    Initialize-SqliteInterop
    foreach ($fila in [Despliega.Sqlite]::Query([IO.Path]::GetFullPath($BaseDatos),$Sql)) {
        $obj=@{}; foreach ($k in $fila.Keys) { $obj[$k]=$fila[$k] }; [pscustomobject]$obj
    }
}
function ConvertTo-SqlLiteral {
    param([AllowNull()][object]$Valor)
    if ($null -eq $Valor) { return 'NULL' }
    $texto=[string]$Valor
    if ($texto.Contains([string][char]0)) { throw 'El valor contiene NUL.' }
    return "'"+$texto.Replace("'","''")+"'"
}
function Get-RutaHistorial {
    if ($env:DESPLIEGA_HISTORIAL) { return $env:DESPLIEGA_HISTORIAL }
    return (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DespliegaUML/historial.sqlite')
}
function Initialize-Historial {
    # Version desconocida o base sin version con datos: rechazar sin tocar tablas.
    param([string]$BaseDatos = (Get-RutaHistorial))
    New-Item -ItemType Directory -Path (Split-Path ([IO.Path]::GetFullPath($BaseDatos)) -Parent) -Force | Out-Null
    $version=@(Invoke-HistorialSql $BaseDatos 'PRAGMA user_version;')
    if ([int]$version[0].user_version -gt 1) { throw 'Version de historial mas nueva; no se modifico.' }
    if ([int]$version[0].user_version -eq 0) {
        $existentes=@(Invoke-HistorialSql $BaseDatos "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';")
        if ($existentes.Count -gt 0) { throw 'Base sin version con tablas existentes: requiere migracion explicita.' }
        Invoke-HistorialSql $BaseDatos (Get-Content -LiteralPath $script:EsquemaHistorial -Raw) | Out-Null
    }
    $tablas=@(Invoke-HistorialSql $BaseDatos "SELECT name FROM sqlite_master WHERE type='table';" | ForEach-Object { $_.name })
    foreach ($t in @('usuario','lenguaje','proyecto','analisis','componente','dependencia','nodo_despliegue')) { if ($tablas -notcontains $t) { throw "Historial incompleto: falta $t." } }
    $definicion=Get-Content -LiteralPath $script:EsquemaHistorial -Raw
    foreach($tabla in [regex]::Matches($definicion,'(?s)CREATE TABLE IF NOT EXISTS (\w+) \((.*?)\n\);')) {
        $nombreTabla=$tabla.Groups[1].Value
        $columnas=@(Invoke-HistorialSql $BaseDatos "PRAGMA table_info('$nombreTabla');" | ForEach-Object { $_.name })
        foreach($col in [regex]::Matches($tabla.Groups[2].Value,'(?m)^    (\w+) (?:TEXT|INTEGER)\b')) {
            if($columnas -notcontains $col.Groups[1].Value){throw "Historial incompleto: columna ausente en $nombreTabla."}
        }
    }
    if (@(Invoke-HistorialSql $BaseDatos 'PRAGMA foreign_key_check;').Count -gt 0) { throw 'Historial con relaciones invalidas.' }
}
function Start-AnalisisHistorial {
    param([string]$BaseDatos, [string]$Ruta, [string]$Nombre)
    Initialize-Historial $BaseDatos
    $hash=[Security.Cryptography.SHA256]::Create()
    try { $idProyecto=([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes([IO.Path]::GetFullPath($Ruta).ToUpperInvariant())))).Replace('-','') } finally { $hash.Dispose() }
    $id=[guid]::NewGuid().ToString('N')
    $ip=ConvertTo-SqlLiteral $idProyecto; $n=ConvertTo-SqlLiteral $Nombre
    $fecha=ConvertTo-SqlLiteral ([DateTime]::UtcNow.ToString('o'))
    Invoke-HistorialSql $BaseDatos "BEGIN IMMEDIATE; INSERT OR IGNORE INTO proyecto VALUES($ip,$n); UPDATE proyecto SET nombre=$n WHERE id_proyecto=$ip; INSERT INTO analisis(id_analisis,id_proyecto,ejecutado_en,estado) VALUES('$id',$ip,$fecha,'en_curso'); COMMIT;" | Out-Null
    return $id
}
function Complete-AnalisisHistorial {
    param([string]$BaseDatos,[string]$Id,[pscustomobject]$Modelo,[pscustomobject]$Despliegue,[long]$DuracionMs,[string]$ErrorTipo)
    $aid=ConvertTo-SqlLiteral $Id
    if ($ErrorTipo) {
        $et=ConvertTo-SqlLiteral $ErrorTipo
        Invoke-HistorialSql $BaseDatos "UPDATE analisis SET estado='error',duracion_ms=$DuracionMs,error_tipo=$et WHERE id_analisis=$aid AND estado='en_curso';" | Out-Null
        return
    }
    $sql=New-Object Text.StringBuilder
    [void]$sql.AppendLine('BEGIN IMMEDIATE;')
    foreach ($c in $Modelo.Componentes) {
        $leng=ConvertTo-SqlLiteral $c.Lenguaje; $cid=ConvertTo-SqlLiteral "$Id/$($c.Id)"
        $nombre=ConvertTo-SqlLiteral $c.Nombre; $est=ConvertTo-SqlLiteral $c.Estereotipo
        $nivel=[int]$Modelo.Niveles[$c.Id]
        [void]$sql.AppendLine("INSERT OR IGNORE INTO lenguaje(nombre) VALUES($leng); INSERT INTO componente VALUES($cid,$aid,(SELECT id_lenguaje FROM lenguaje WHERE nombre=$leng),$nombre,$est,$([int]$c.Archivos),$([int]$c.Lineas),$nivel);")
    }
    foreach ($d in $Modelo.Dependencias) {
        $o=ConvertTo-SqlLiteral "$Id/$($d.Origen)"; $dest=ConvertTo-SqlLiteral "$Id/$($d.Destino)"
        [void]$sql.AppendLine("INSERT INTO dependencia(id_analisis,id_origen,id_destino) VALUES($aid,$o,$dest);")
    }
    foreach ($n in $Despliegue.Nodos) {
        $nid=ConvertTo-SqlLiteral "$Id/$($n.Id)"; $nombre=ConvertTo-SqlLiteral $n.Nombre; $tipo=ConvertTo-SqlLiteral $n.Tipo; $puertos=ConvertTo-SqlLiteral ($n.Puertos -join ',')
        [void]$sql.AppendLine("INSERT INTO nodo_despliegue VALUES($nid,$aid,$nombre,$tipo,$puertos);")
    }
    $ciclos=[int]($Modelo.Ciclos.Count -gt 0)
    [void]$sql.AppendLine("UPDATE analisis SET estado='completado',duracion_ms=$DuracionMs,total_archivos=$([int]$Modelo.TotalArchivos),total_lineas=$([int]$Modelo.TotalLineas),total_componentes=$($Modelo.Componentes.Count),total_nodos=$($Despliegue.Nodos.Count),tiene_ciclos=$ciclos WHERE id_analisis=$aid AND estado='en_curso'; COMMIT;")
    Invoke-HistorialSql $BaseDatos $sql.ToString() | Out-Null
}
function Invoke-AnalisisRegistrado {
    # Solo se persiste tipo de error, nunca contenido ni rutas del proyecto.
    param([string]$Ruta,[string]$NombreSugerido,[string]$BaseDatos=(Get-RutaHistorial),[switch]$SinHistorial)
    $reloj=[Diagnostics.Stopwatch]::StartNew(); $id=$null
    if (-not $SinHistorial) {
        $nombre=$NombreSugerido; if (-not $nombre) { $nombre=Split-Path $Ruta -Leaf }
        $id=Start-AnalisisHistorial $BaseDatos $Ruta $nombre
    }
    try {
        $m=Invoke-AnalisisProyecto -Ruta $Ruta -NombreSugerido $NombreSugerido
        $d=Invoke-AnalisisDespliegue -Modelo $m
        $reloj.Stop()
        if ($id) { Complete-AnalisisHistorial -BaseDatos $BaseDatos -Id $id -Modelo $m -Despliegue $d -DuracionMs $reloj.ElapsedMilliseconds }
        return [pscustomobject]@{ Modelo=$m; Despliegue=$d; Id=$id; DuracionMs=$reloj.ElapsedMilliseconds }
    } catch {
        $reloj.Stop()
        if ($id) { Complete-AnalisisHistorial -BaseDatos $BaseDatos -Id $id -DuracionMs $reloj.ElapsedMilliseconds -ErrorTipo $_.Exception.GetType().Name }
        throw
    }
}
