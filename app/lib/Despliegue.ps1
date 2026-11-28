# Analizador de despliegue.
# Detecta los artefactos desplegables y los nodos fisicos donde se ejecutan,
# para construir el diagrama de despliegue.

Set-StrictMode -Version Latest

function Get-ArchivosDespliegue {
    # Devuelve los archivos de configuracion de despliegue del proyecto.
    param([string]$Ruta, [array]$Archivos)
    $patrones = @(
        'Dockerfile', 'docker-compose.yml', 'docker-compose.yaml', '.dockerignore',
        'Procfile', 'app.yaml', 'vercel.json', 'netlify.toml', 'render.yaml',
        'railway.json', 'fly.toml', 'now.json', 'firebase.json', 'serverless.yml',
        '.env', '.env.example', '.env.local', 'nginx.conf', 'Caddyfile',
        'Jenkinsfile', '.gitlab-ci.yml', 'azure-pipelines.yml', 'buildspec.yml'
    )
    $encontrados = New-Object System.Collections.ArrayList
    foreach ($a in $Archivos) {
        if ($patrones -contains $a.Name) { $null = $encontrados.Add($a) }
        elseif ($a.FullName -match '\.github[\\/]workflows[\\/].*\.ya?ml$') { $null = $encontrados.Add($a) }
        elseif ($a.Name -match '\.surge\.(sh|json)$') { $null = $encontrados.Add($a) }
    }
    return $encontrados
}

function Get-PuertosExpuestos {
    # Extrae los puertos que el proyecto expone (Dockerfile, .env, codigo).
    param([string]$Ruta, [array]$ArchivosDespliegue, [array]$FuenteCodigo)
    $puertos = New-Object System.Collections.ArrayList

    foreach ($a in $ArchivosDespliegue) {
        if ($a.Name -notmatch 'Dockerfile') { continue }
        try {
            foreach ($linea in (Get-Content -LiteralPath $a.FullName)) {
                if ($linea -match '^\s*(?i)EXPOSE\s+(.+)$') {
                    foreach($p in [regex]::Matches($matches[1],'(?:^|\s)(\d{1,5})(?:/(?:tcp|udp))?(?=\s|$)')) {
                        $null=$puertos.Add([int]$p.Groups[1].Value)
                    }
                }
            }
        } catch { }
    }

    foreach ($a in $ArchivosDespliegue) {
        if ($a.Name -notmatch '^\.env') { continue }
        try {
            foreach ($linea in (Get-Content -LiteralPath $a.FullName)) {
                $m = [regex]::Match($linea, '(?i)^\s*(?:PORT|SERVER_PORT|APP_PORT)\s*=\s*(\d+)')
                if ($m.Success) { $null = $puertos.Add([int]$m.Groups[1].Value) }
            }
        } catch { }
    }

    # Puertos declarados en el codigo fuente. Se excluyen las librerias de
    # terceros vendorizadas: en ratinai, libs/PHPMailer aportaba los puertos
    # 25, 110 y 465 (correo), que no son del proyecto.
    foreach ($a in $FuenteCodigo) {
        $ext = [System.IO.Path]::GetExtension($a.Name).ToLower()
        if ($ext -notin @('.js', '.ts', '.py', '.cs', '.php', '.java', '.go')) { continue }
        if ($a.FullName -match '[\\/](libs?|vendor|third[-_]?party|node_modules|bower_components)[\\/]') { continue }
        try {
            $texto = Get-Content -LiteralPath $a.FullName -Raw -ErrorAction Stop
            foreach ($m in [regex]::Matches($texto, '(?i)\b(?:listen|port)\s*[\(=:]\s*(\d{2,5})\b')) {
                $p = [int]$m.Groups[1].Value
                if ($p -ge 1 -and $p -le 65535) { $null = $puertos.Add($p) }
            }
        } catch { }
    }
    return ($puertos | Where-Object { $_ -ge 1 -and $_ -le 65535 } | Sort-Object -Unique)
}

function Get-ServiciosCompose {
    # Lee docker-compose y devuelve los servicios con su imagen y puertos.
    # Parser por indentacion: los servicios son los hijos directos de "services:".
    param([string]$RutaArchivo)
    $servicios = New-Object System.Collections.ArrayList
    try { $texto = Get-Content -LiteralPath $RutaArchivo -Raw -ErrorAction Stop } catch { return $servicios }
    $lineas = $texto -split "`n"

    $indentacionServicios = -1
    $indentacionServicio  = -1
    $actual = $null

    foreach ($linea in $lineas) {
        $sinComentario = ($linea -split '#')[0]
        if (-not $sinComentario.Trim()) { continue }
        $indentacion = $sinComentario.Length - $sinComentario.TrimStart(' ').Length

        # Entrada al bloque "services:"
        if ($sinComentario -match '^(\s*)services\s*:\s*$') {
            $indentacionServicios = $indentacion
            $actual = $null
            continue
        }
        if ($indentacionServicios -lt 0) { continue }

        # Salida del bloque (otra clave de primer nivel: volumes, networks, ...)
        if ($indentacion -le $indentacionServicios -and $sinComentario -match '^\s*\w+\s*:') { break }

        # Nombre de servicio: hijo directo de "services:", a un nivel mas.
        $mServicio = [regex]::Match($sinComentario, '^(\s+)([a-zA-Z0-9_\-]+)\s*:\s*$')
        if ($mServicio.Success) {
            $ind = $mServicio.Groups[1].Value.Length
            if ($indentacionServicio -lt 0) { $indentacionServicio = $ind }
            if ($ind -eq $indentacionServicio) {
                if ($actual) { $null = $servicios.Add($actual) }
                $actual = [pscustomobject]@{ Nombre = $mServicio.Groups[2].Value; Imagen = ''; Puertos = @() }
                continue
            }
        }

        # Propiedades del servicio actual (solo si estamos dentro de uno).
        if ($actual) {
            $mImagen = [regex]::Match($sinComentario, '^\s+image\s*:\s*(\S+)')
            if ($mImagen.Success) { $actual.Imagen = $mImagen.Groups[1].Value.Trim('"',"'") }
            $mPuerto = [regex]::Match($sinComentario, '^\s+-\s*"?(\d+):(\d+)"?')
            if ($mPuerto.Success) { $actual.Puertos += [int]$mPuerto.Groups[2].Value }
        }
    }
    if ($actual) { $null = $servicios.Add($actual) }
    return $servicios
}

function Get-PipelinesCI {
    # Detecta los pipelines de integracion continua y sus etapas.
    param([string]$Ruta, [array]$ArchivosDespliegue)
    $pipelines = New-Object System.Collections.ArrayList
    foreach ($a in $ArchivosDespliegue) {
        $esPipeline = $a.FullName -match '\.github[\\/]workflows[\\/]' -or
                      $a.Name -in @('Jenkinsfile', '.gitlab-ci.yml', 'azure-pipelines.yml', 'buildspec.yml')
        if (-not $esPipeline) { continue }
        $etapas = New-Object System.Collections.ArrayList
        try {
            $texto = Get-Content -LiteralPath $a.FullName -Raw -ErrorAction Stop
            $lineasYaml = $texto -split "`n"
            # Etapas = trabajos bajo "jobs:", que son hijos directos de esa clave.
            $indentJobs = -1
            $indentEtapa = -1
            foreach ($linea in $lineasYaml) {
                $sinComentario = ($linea -split '#')[0]
                if (-not $sinComentario.Trim()) { continue }
                $ind = $sinComentario.Length - $sinComentario.TrimStart(' ').Length
                if ($sinComentario -match '^(\s*)jobs\s*:\s*$') { $indentJobs = $ind; continue }
                if ($indentJobs -lt 0) { continue }
                if ($ind -le $indentJobs) { break }
                $m = [regex]::Match($sinComentario, '^(\s+)([a-zA-Z0-9_\-]+)\s*:\s*$')
                if ($m.Success) {
                    $indEtapa = $m.Groups[1].Value.Length
                    if ($indentEtapa -lt 0) { $indentEtapa = $indEtapa }
                    if ($indEtapa -eq $indentEtapa) {
                        $nombre = $m.Groups[2].Value
                        if ($nombre -notin @('steps', 'env', 'with', 'strategy', 'permissions')) {
                            $null = $etapas.Add($nombre)
                        }
                    }
                }
            }
        } catch { }
        $plataforma = 'GitHub Actions'
        if ($a.Name -eq 'Jenkinsfile') { $plataforma = 'Jenkins' }
        elseif ($a.Name -eq '.gitlab-ci.yml') { $plataforma = 'GitLab CI' }
        elseif ($a.Name -eq 'azure-pipelines.yml') { $plataforma = 'Azure Pipelines' }
        elseif ($a.Name -eq 'buildspec.yml') { $plataforma = 'AWS CodeBuild' }

        $null = $pipelines.Add([pscustomobject]@{
            Nombre = $a.Name; Ruta = $a.FullName; Plataforma = $plataforma
            Etapas = $etapas
        })
    }
    return $pipelines
}

function Get-PlataformaDestino {
    # Deduce donde se publica la aplicacion a partir de los archivos presentes.
    param([string]$Ruta, [array]$ArchivosDespliegue, [array]$Pipelines)
    $destinos = New-Object System.Collections.ArrayList

    $marcadores = @(
        @{ Archivo = 'vercel.json';       Nombre = 'Vercel';        Tipo = 'cloud' },
        @{ Archivo = 'netlify.toml';      Nombre = 'Netlify';       Tipo = 'cloud' },
        @{ Archivo = 'render.yaml';       Nombre = 'Render';        Tipo = 'cloud' },
        @{ Archivo = 'railway.json';      Nombre = 'Railway';       Tipo = 'cloud' },
        @{ Archivo = 'fly.toml';          Nombre = 'Fly.io';        Tipo = 'cloud' },
        @{ Archivo = 'firebase.json';     Nombre = 'Firebase';      Tipo = 'cloud' },
        @{ Archivo = 'app.yaml';          Nombre = 'App Engine';    Tipo = 'cloud' },
        @{ Archivo = 'serverless.yml';    Nombre = 'Serverless';    Tipo = 'cloud' },
        @{ Archivo = 'Procfile';          Nombre = 'PaaS (Heroku)'; Tipo = 'cloud' }
    )
    foreach ($m in $marcadores) {
        if (Test-Path (Join-Path $Ruta $m.Archivo)) {
            $null = $destinos.Add([pscustomobject]@{ Nombre = $m.Nombre; Tipo = $m.Tipo })
        }
    }

    # Hosting estatico publicado por el pipeline (GitHub Pages, surge, etc.)
    foreach ($p in $Pipelines) {
        try {
            $texto = Get-Content -LiteralPath $p.Ruta -Raw
            if ($texto -match '(?i)pages|deploy-pages|gh-pages') {
                if (($destinos | Where-Object { $_.Nombre -eq 'GitHub Pages' }).Count -eq 0) {
                    $null = $destinos.Add([pscustomobject]@{ Nombre = 'GitHub Pages'; Tipo = 'cloud' })
                }
            }
            if ($texto -match '(?i)surge') {
                if (($destinos | Where-Object { $_.Nombre -eq 'Surge' }).Count -eq 0) {
                    $null = $destinos.Add([pscustomobject]@{ Nombre = 'Surge'; Tipo = 'cloud' })
                }
            }
            if ($texto -match '(?i)azure') {
                if (($destinos | Where-Object { $_.Nombre -eq 'Azure' }).Count -eq 0) {
                    $null = $destinos.Add([pscustomobject]@{ Nombre = 'Azure'; Tipo = 'cloud' })
                }
            }
            if ($texto -match '(?i)aws|ecs|s3|lambda') {
                if (($destinos | Where-Object { $_.Nombre -eq 'AWS' }).Count -eq 0) {
                    $null = $destinos.Add([pscustomobject]@{ Nombre = 'AWS'; Tipo = 'cloud' })
                }
            }
        } catch { }
    }

    if ($destinos.Count -eq 0) {
        $null = $destinos.Add([pscustomobject]@{ Nombre = 'Equipo local'; Tipo = 'local' })
    }
    return $destinos
}

function Get-NodosDespliegue {
    # Construye los nodos (hardware / entorno de ejecucion) del despliegue.
    param(
        [string]$Ruta,
        [array]$ArchivosDespliegue,
        [array]$Pipelines,
        [array]$Destinos,
        [array]$ServiciosCompose,
        [array]$Puertos,
        [array]$Componentes
    )
    $nodos = New-Object System.Collections.ArrayList
    $i = 0

    $tieneDocker = (Test-Path (Join-Path $Ruta 'Dockerfile')) -or $ServiciosCompose.Count -gt 0

    # Cliente inferido segun el codigo; PowerShell no implica navegador web.
    $esPowerShell=[bool]($Componentes | Where-Object { $_.PSObject.Properties['Lenguaje'] -and $_.Lenguaje -eq 'PowerShell' })
    $i++
    $nodoCliente = [pscustomobject]@{
        Id = "N$i"; Nombre = 'Cliente'; Tipo = 'device'
        So = if($esPowerShell){'Windows / PowerShell (inferido)'}else{'Cliente no identificado (inferido)'}; Cpu = ''; Memoria = ''
        Artefactos = New-Object System.Collections.ArrayList
        Puertos = @(); Detalle = 'Dispositivo del usuario final'
    }
    $null = $nodoCliente.Artefactos.Add('Interfaz de usuario')
    $null = $nodos.Add($nodoCliente)

    if ($tieneDocker) {
        $i++
        $nodoCont = [pscustomobject]@{
            Id = "N$i"; Nombre = 'Contenedor Docker'; Tipo = 'container'
            So = 'Linux (imagen base)'; Cpu = 'segun docker-compose'; Memoria = 'segun docker-compose'
            Artefactos = New-Object System.Collections.ArrayList
            Puertos = $Puertos; Detalle = 'Empaquetado del artefacto desplegable'
        }
        $null = $nodoCont.Artefactos.Add('Imagen Docker')
        $null = $nodos.Add($nodoCont)

        foreach ($s in $ServiciosCompose) {
            $i++
            $n = [pscustomobject]@{
                Id = "N$i"; Nombre = "Servicio: $($s.Nombre)"; Tipo = 'container'
                So = if ($s.Imagen) { $s.Imagen } else { 'imagen a construir' }
                Cpu = ''; Memoria = ''
                Artefactos = New-Object System.Collections.ArrayList
                Puertos = $s.Puertos; Detalle = 'Servicio declarado en docker-compose'
            }
            $null = $n.Artefactos.Add($s.Nombre)
            $null = $nodos.Add($n)
        }
    }

    # Nodo del servidor de aplicacion / hosting.
    foreach ($d in $Destinos) {
        $i++
        $n = [pscustomobject]@{
            Id = "N$i"; Nombre = $d.Nombre; Tipo = if ($d.Tipo -eq 'cloud') { 'cloudRegion' } else { 'executionEnvironment' }
            So = if ($d.Tipo -eq 'cloud') { 'Servicio gestionado (inferido)' } else { 'Entorno local (inferido)' }
            Cpu = ''; Memoria = ''
            Artefactos = New-Object System.Collections.ArrayList
            Puertos = $Puertos; Detalle = 'Destino de publicacion'
        }
        $null = $n.Artefactos.Add('Aplicacion publicada')
        $null = $nodos.Add($n)
    }

    # Nodo del servidor de integracion continua.
    if ($Pipelines.Count -gt 0) {
        $i++
        $n = [pscustomobject]@{
            Id = "N$i"; Nombre = 'Servidor CI/CD'; Tipo = 'executionEnvironment'
            So = ($Pipelines | ForEach-Object { $_.Plataforma } | Select-Object -Unique) -join ', '
            Cpu = ''; Memoria = ''
            Artefactos = New-Object System.Collections.ArrayList
            Puertos = @(); Detalle = 'Definiciones de automatizacion; ejecucion no verificada'
        }
        foreach ($p in $Pipelines) { $null = $n.Artefactos.Add($p.Nombre) }
        $null = $nodos.Add($n)
    }

    # Nodo de base de datos si hay indicios.
    $hayBD = $false
    $motorBD = @()
    $haySQLite=$false
    foreach($relativa in @('app/lib/Persistencia.ps1','lib/Persistencia.ps1')) {
        $candidato=Join-Path $Ruta $relativa
        if((Test-Path -LiteralPath $candidato -PathType Leaf) -and ((Get-Content -LiteralPath $candidato -Raw) -match 'winsqlite3\.dll')) {
            $haySQLite=$true; $hayBD=$true; $motorBD+='SQLite local'
        }
    }
    foreach ($c in $Componentes) {
        if ($c.Estereotipo -eq 'database') { $hayBD = $true }
    }
    foreach ($s in $ServiciosCompose) {
        if ($s.Imagen -match '(?i)postgres|mysql|mongo|maria|redis|sqlserver') {
            $hayBD = $true; $motorBD += $s.Imagen
        }
    }
    foreach ($a in $ArchivosDespliegue) {
        if ($a.Name -match '^\.env') {
            try {
                $t = Get-Content -LiteralPath $a.FullName -Raw
                foreach ($m in [regex]::Matches($t, '(?im)^\s*\w*(?:DATABASE_URL|DB_HOST|MONGO_URI|REDIS_URL)\s*=\s*(\S+)')) {
                    # Solo conservar el tipo de motor. La URI puede incluir claves.
                    $hayBD = $true
                    $valor = $m.Groups[1].Value
                    if ($valor -match '^(?i)(postgres(?:ql)?|mysql|mongodb|redis|sqlserver):') { $motorBD += $matches[1] }
                }
            } catch { }
        }
    }
    if ($hayBD) {
        $i++
        $n = [pscustomobject]@{
            Id = "N$i"; Nombre = if($haySQLite){'Historial SQLite local'}else{'Servidor de base de datos (inferido)'}; Tipo = 'executionEnvironment'
            So = if ($motorBD.Count) { ($motorBD | Select-Object -Unique) -join ', ' } else { 'Motor no identificado (inferencia)' }
            Cpu = ''; Memoria = ''
            Artefactos = New-Object System.Collections.ArrayList
            Puertos = @(); Detalle = 'Almacenamiento inferido; verificar motor y conexiones'
        }
        $null = $n.Artefactos.Add('Base de datos')
        $null = $nodos.Add($n)
    }

    return $nodos
}

function Get-ArtefactosDespliegue {
    # Define los artefactos desplegables a partir del tipo de proyecto.
    param([array]$Tipos, [array]$Componentes, [bool]$HayBaseDeDatos)
    $artefactos = New-Object System.Collections.ArrayList
    $i = 0

    $tieneFront = $false
    foreach ($c in $Componentes) {
        if ($c.Estereotipo -eq 'interface') { $tieneFront = $true }
    }

    if ($Tipos -contains 'Node.js' -or $Tipos -contains '.NET' -or $Tipos -contains 'Python' -or
        $Tipos -contains 'Java' -or $Tipos -contains 'Go' -or $Tipos -contains 'PHP' -or
        $Tipos -contains 'Kotlin' -or $Tipos -contains 'Ruby' -or $Tipos -contains 'Rust') {
        $i++
        $null = $artefactos.Add([pscustomobject]@{
            Id = "A$i"; Nombre = 'Aplicacion (servidor)'; Tipo = 'executable'
            Componentes = @($Componentes | Where-Object { $_.Estereotipo -in @('application', 'service', 'library') } | ForEach-Object { $_.Id })
        })
    }
    if ($tieneFront) {
        $i++
        $null = $artefactos.Add([pscustomobject]@{
            Id = "A$i"; Nombre = 'Interfaz web'; Tipo = 'file'
            Componentes = @($Componentes | Where-Object { $_.Estereotipo -eq 'interface' } | ForEach-Object { $_.Id })
        })
    }
    # La base de datos solo es un artefacto si el proyecto realmente tiene una:
    # antes aparecia siempre, incluso en un repositorio que solo define un
    # bucket de S3 en Terraform.
    if ($HayBaseDeDatos) {
        $i++
        $null = $artefactos.Add([pscustomobject]@{
            Id = "A$i"; Nombre = 'Base de datos'; Tipo = 'data'
            Componentes = @($Componentes | Where-Object { $_.Estereotipo -eq 'database' } | ForEach-Object { $_.Id })
        })
    }
    return $artefactos
}

function Invoke-AnalisisDespliegue {
    # Punto de entrada: analiza el despliegue a partir del modelo del proyecto.
    param([pscustomobject]$Modelo)

    $archivosTodos = @(Get-ArchivosProyecto -Ruta $Modelo.Ruta)
    $archivosDespliegue = @(Get-ArchivosDespliegue -Ruta $Modelo.Ruta -Archivos $archivosTodos)
    $puertos    = @(Get-PuertosExpuestos -Ruta $Modelo.Ruta -ArchivosDespliegue $archivosDespliegue -FuenteCodigo $archivosTodos)
    $servicios  = New-Object System.Collections.ArrayList
    foreach ($a in $archivosDespliegue) {
        if ($a.Name -match 'docker-compose') {
            foreach ($s in (Get-ServiciosCompose -RutaArchivo $a.FullName)) { $null = $servicios.Add($s) }
        }
    }
    $pipelines  = @(Get-PipelinesCI -Ruta $Modelo.Ruta -ArchivosDespliegue $archivosDespliegue)
    $destinos   = @(Get-PlataformaDestino -Ruta $Modelo.Ruta -ArchivosDespliegue $archivosDespliegue -Pipelines $pipelines)
    $nodos      = @(Get-NodosDespliegue -Ruta $Modelo.Ruta -ArchivosDespliegue $archivosDespliegue -Pipelines $pipelines -Destinos $destinos -ServiciosCompose $servicios -Puertos $puertos -Componentes $Modelo.Componentes)
    # Una base de datos es real si hay un componente con ese estereotipo o un
    # nodo de base de datos; de lo contrario el artefacto no debe aparecer.
    $hayBD = [bool]($Modelo.Componentes | Where-Object { $_.Estereotipo -eq 'database' }) -or
             [bool]($nodos | Where-Object { $_.Nombre -match 'base de datos' })
    $artefactos = @(Get-ArtefactosDespliegue -Tipos $Modelo.Tipos -Componentes $Modelo.Componentes -HayBaseDeDatos $hayBD)

    return [pscustomobject]@{
        ArchivosConfig = @($archivosDespliegue)
        Puertos        = @($puertos)
        Servicios      = @($servicios)
        Pipelines      = @($pipelines)
        Destinos       = @($destinos)
        Nodos          = @($nodos)
        Artefactos     = @($artefactos)
        TieneDocker    = (Test-Path (Join-Path $Modelo.Ruta 'Dockerfile')) -or $servicios.Count -gt 0
    }
}
