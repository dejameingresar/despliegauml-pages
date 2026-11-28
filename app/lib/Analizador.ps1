# Analizador de proyectos.
# Detecta el stack tecnologico, los modulos del codigo y las dependencias
# entre ellos, para construir el diagrama de componentes.

Set-StrictMode -Version Latest

$script:ExtensionesLenguaje = @{
    '.js'   = 'JavaScript'; '.mjs' = 'JavaScript'; '.cjs' = 'JavaScript'
    '.ts'   = 'TypeScript'; '.tsx' = 'TypeScript'; '.jsx' = 'JavaScript'
    '.py'   = 'Python'; '.pyw' = 'Python'
    '.cs'   = 'C#'
    '.java' = 'Java'
    '.go'   = 'Go'
    '.php'  = 'PHP'
    '.rb'   = 'Ruby'
    '.rs'   = 'Rust'
    '.kt'   = 'Kotlin'; '.kts' = 'Kotlin'
    '.swift'= 'Swift'
    '.c'    = 'C'; '.h' = 'C'
    '.cpp'  = 'C++'; '.hpp' = 'C++'; '.cc' = 'C++'
    '.html' = 'HTML'; '.htm' = 'HTML'
    '.css'  = 'CSS'; '.scss' = 'SCSS'; '.sass' = 'SCSS'; '.less' = 'CSS'
    '.sql'  = 'SQL'
    '.sh'   = 'Shell'; '.bash' = 'Shell'; '.zsh' = 'Shell'
    '.ps1'  = 'PowerShell'; '.psm1' = 'PowerShell'; '.psd1' = 'PowerShell'
    '.bat'  = 'Batch'; '.cmd' = 'Batch'
    '.yml'  = 'YAML'; '.yaml' = 'YAML'
    '.json' = 'JSON'; '.xml' = 'XML'; '.md' = 'Markdown'
    # Plantillas y lenguajes de infraestructura o dominio.
    '.tf'     = 'Terraform'; '.tfvars' = 'Terraform'
    '.ipynb'  = 'Jupyter'
    '.cshtml' = 'Razor'; '.razor' = 'Razor'
    '.ejs'    = 'EJS'; '.hbs' = 'Handlebars'; '.pug' = 'Pug'
    '.vue'    = 'Vue'; '.svelte' = 'Svelte'
    '.gradle' = 'Gradle'
    '.cob'    = 'COBOL'; '.cbl' = 'COBOL'
    '.dart'   = 'Dart'
    '.r'      = 'R'; '.jl' = 'Julia'
    '.scala'  = 'Scala'; '.pl' = 'Perl'; '.lua' = 'Lua'
    '.fs'     = 'F#'; '.vb' = 'Visual Basic'
}

$script:CarpetasIgnoradas = @(
    '.git', 'node_modules', 'dist', 'build', 'out', 'bin', 'obj', 'target',
    'vendor', '__pycache__', '.venv', 'venv', 'env', '.next', '.nuxt',
    'coverage', '.pytest_cache', '.mypy_cache', '.idea', '.vscode',
    'packages', 'Debug', 'Release', '.dart_tool', '_site', '.terraform', 'reportes'
)

# Lenguajes que cuentan como codigo fuente. Los de configuracion (YAML, JSON,
# XML, Markdown) no forman componentes por si solos: describen o documentan.
$script:LenguajesCodigo = @(
    'JavaScript', 'TypeScript', 'Python', 'C#', 'Java', 'Go', 'PHP', 'Ruby',
    'Rust', 'Kotlin', 'Swift', 'C', 'C++', 'HTML', 'CSS', 'SCSS', 'SQL',
    'Shell', 'PowerShell', 'Batch', 'Terraform', 'Jupyter', 'Razor', 'EJS',
    'Handlebars', 'Pug', 'Vue', 'Svelte', 'Gradle', 'COBOL', 'Dart', 'R',
    'Julia', 'Scala', 'Perl', 'Lua', 'F#', 'Visual Basic'
)

function Test-RutaIgnorada {
    param([string]$Nombre)
    foreach ($ignorada in $script:CarpetasIgnoradas) {
        if ($Nombre -eq $ignorada) { return $true }
    }
    return $false
}

function Get-ArchivosProyecto {
    # Devuelve los archivos de codigo del proyecto, sin las carpetas ignoradas.
    [CmdletBinding()]
    param(
        [string]$Ruta,
        [ValidateRange(1,1000000)][int]$MaxArchivos = 4000
    )
    $resultado = New-Object System.Collections.ArrayList
    $pila = New-Object System.Collections.Stack
    $pila.Push($Ruta)
    while ($pila.Count -gt 0) {
        $actual = $pila.Pop()
        try {
            $entradas = Get-ChildItem -LiteralPath $actual -Force -ErrorAction Stop
        } catch { Write-Warning 'No se pudo leer una carpeta; el analisis es parcial.'; continue }
        foreach ($e in $entradas) {
            # No seguir junctions/symlinks: pueden salir de la raiz o formar ciclos.
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($e.PSIsContainer) {
                if (-not (Test-RutaIgnorada $e.Name)) { $pila.Push($e.FullName) }
            } else {
                $null = $resultado.Add($e)
                if ($resultado.Count -ge $MaxArchivos) {
                    Write-Warning "Limite de $MaxArchivos archivos alcanzado; el analisis puede ser parcial."
                    return $resultado
                }
            }
        }
    }
    return $resultado
}

function Get-LenguajeDeArchivo {
    param([string]$NombreArchivo)
    $ext = [System.IO.Path]::GetExtension($NombreArchivo).ToLower()
    if ($script:ExtensionesLenguaje.ContainsKey($ext)) { return $script:ExtensionesLenguaje[$ext] }
    return $null
}

function Get-TipoProyecto {
    # Detecta las tecnologias presentes en la raiz del proyecto.
    param([string]$Ruta, [array]$Archivos)
    $tipos = New-Object System.Collections.ArrayList
    $marcadores = @(
        @{ Archivo = 'package.json';      Tipo = 'Node.js' },
        @{ Archivo = 'pyproject.toml';    Tipo = 'Python' },
        @{ Archivo = 'requirements.txt';  Tipo = 'Python' },
        @{ Archivo = 'setup.py';          Tipo = 'Python' },
        @{ Archivo = 'composer.json';     Tipo = 'PHP' },
        @{ Archivo = 'go.mod';            Tipo = 'Go' },
        @{ Archivo = 'pom.xml';           Tipo = 'Java' },
        @{ Archivo = 'build.gradle';      Tipo = 'Java' },
        @{ Archivo = 'Gemfile';           Tipo = 'Ruby' },
        @{ Archivo = 'Cargo.toml';        Tipo = 'Rust' },
        @{ Archivo = 'Dockerfile';        Tipo = 'Docker' },
        @{ Archivo = 'docker-compose.yml';Tipo = 'Docker Compose' },
        @{ Archivo = 'docker-compose.yaml';Tipo = 'Docker Compose' }
    )
    foreach ($m in $marcadores) {
        if (Test-Path (Join-Path $Ruta $m.Archivo)) {
            if ($tipos -notcontains $m.Tipo) { $null = $tipos.Add($m.Tipo) }
        }
    }
    # Proyectos .NET: cualquier .csproj o .sln del arbol (no solo la raiz).
    $csproj = Get-ChildItem -LiteralPath $Ruta -Filter '*.csproj' -Recurse -ErrorAction SilentlyContinue -Depth 3 |
        Where-Object { $_.FullName -notmatch '[\\/](bin|obj)[\\/]' }
    $sln = Get-ChildItem -LiteralPath $Ruta -Filter '*.sln' -Recurse -ErrorAction SilentlyContinue -Depth 3
    if ($csproj -or $sln) {
        $null = $tipos.Add('.NET')
    }
    # Proyecto PowerShell: manifiesto .psd1 o modulos .psm1 del arbol.
    if ((Get-ChildItem -LiteralPath $Ruta -Filter '*.psd1' -Recurse -ErrorAction SilentlyContinue -Depth 3) -or
        (Get-ChildItem -LiteralPath $Ruta -Filter '*.psm1' -Recurse -ErrorAction SilentlyContinue -Depth 3)) {
        $null = $tipos.Add('PowerShell')
    }
    # Terraform y Jupyter: se detectan por sus archivos, no por un manifiesto.
    if (Get-ChildItem -LiteralPath $Ruta -Filter '*.tf' -Recurse -ErrorAction SilentlyContinue -Depth 3) {
        $null = $tipos.Add('Terraform')
    }
    if (Get-ChildItem -LiteralPath $Ruta -Filter '*.ipynb' -Recurse -ErrorAction SilentlyContinue -Depth 3) {
        $null = $tipos.Add('Jupyter')
    }
    if (Get-ChildItem -LiteralPath $Ruta -Filter '*.gradle' -Recurse -ErrorAction SilentlyContinue -Depth 3) {
        if ($tipos -notcontains 'Java') { $null = $tipos.Add('Java') }
    }
    # Segun la composicion de archivos: PowerShell, frontend web, SQL.
    if ($Archivos) {
        $extensiones = @{}
        foreach ($a in $Archivos) {
            $e = [System.IO.Path]::GetExtension($a.Name).ToLower()
            if ($e) { if ($extensiones.ContainsKey($e)) { $extensiones[$e]++ } else { $extensiones[$e] = 1 } }
        }
        $ps1 = 0; if ($extensiones.ContainsKey('.ps1')) { $ps1 = $extensiones['.ps1'] }
        $psm = 0; if ($extensiones.ContainsKey('.psm1')) { $psm = $extensiones['.psm1'] }
        if (($ps1 + $psm) -ge 3 -and $tipos -notcontains 'PowerShell') { $null = $tipos.Add('PowerShell') }
        $sql = 0; if ($extensiones.ContainsKey('.sql')) { $sql = $extensiones['.sql'] }
        if ($sql -gt 0) { $null = $tipos.Add('SQL') }

        # Tecnologia por lenguaje predominante del codigo. Muchos proyectos no
        # traen manifiesto (un .java suelto, un .kt sin build.gradle), y sin
        # esto se reportaban como "no identificadas" teniendo cientos de
        # archivos de un lenguaje claro.
        $conteoPorLenguaje = @{}
        foreach ($a in $Archivos) {
            $leng = Get-LenguajeDeArchivo $a.Name
            if (-not $leng) { continue }
            if ($script:LenguajesCodigo -notcontains $leng) { continue }
            # Las plantillas web acompanan a otro lenguaje; no definen el stack
            # por si solas.
            if ($leng -in @('HTML', 'CSS', 'SCSS', 'Markdown', 'JSON', 'XML', 'YAML')) { continue }
            if ($conteoPorLenguaje.ContainsKey($leng)) { $conteoPorLenguaje[$leng]++ }
            else { $conteoPorLenguaje[$leng] = 1 }
        }

        $tecnologiaDelLenguaje = @{
            'JavaScript' = 'Node.js'; 'TypeScript' = 'Node.js'; 'Python' = 'Python'
            'C#' = '.NET'; 'Java' = 'Java'; 'Kotlin' = 'Kotlin'; 'Go' = 'Go'
            'PHP' = 'PHP'; 'Ruby' = 'Ruby'; 'Rust' = 'Rust'; 'Swift' = 'Swift'
            'C' = 'C'; 'C++' = 'C++'; 'COBOL' = 'COBOL'; 'Dart' = 'Dart'
            'Razor' = '.NET'; 'Vue' = 'Node.js'; 'Svelte' = 'Node.js'
            'Jupyter' = 'Jupyter'; 'Terraform' = 'Terraform'
        }
        $ordenados = $conteoPorLenguaje.GetEnumerator() | Sort-Object Value -Descending
        if ($ordenados) {
            $principal = $ordenados | Select-Object -First 1
            if ($tecnologiaDelLenguaje.ContainsKey($principal.Key)) {
                $tec = $tecnologiaDelLenguaje[$principal.Key]
                if ($tipos -notcontains $tec) { $null = $tipos.Add($tec) }
            }
            # Un segundo lenguaje con presencia significativa tambien es stack.
            foreach ($par in ($ordenados | Select-Object -Skip 1)) {
                if ($par.Value -ge [Math]::Max(3, $principal.Value * 0.3)) {
                    if ($tecnologiaDelLenguaje.ContainsKey($par.Key)) {
                        $tec = $tecnologiaDelLenguaje[$par.Key]
                        if ($tipos -notcontains $tec) { $null = $tipos.Add($tec) }
                    }
                }
            }
        }

        # Frontend web solo si hay una cantidad real de HTML/CSS, no un archivo
        # suelto de ejemplo dentro de un proyecto de otro stack.
        $html = 0; if ($extensiones.ContainsKey('.html')) { $html = $extensiones['.html'] }
        $css  = 0; if ($extensiones.ContainsKey('.css')) { $css = $extensiones['.css'] }
        $scss = 0; if ($extensiones.ContainsKey('.scss')) { $scss = $extensiones['.scss'] }
        $tpl  = 0
        foreach ($t in @('.ejs', '.cshtml', '.vue', '.svelte', '.hbs')) {
            if ($extensiones.ContainsKey($t)) { $tpl += $extensiones[$t] }
        }
        if (($html + $css + $scss + $tpl) -ge 3) { $null = $tipos.Add('Frontend web') }
    }
    return $tipos
}

function Get-NombreProyecto {
    param([string]$Ruta, [string]$NombreSugerido)
    # Un nombre explicito (por ejemplo, el del repositorio clonado) manda sobre
    # lo que declare el manifiesto: es el nombre con el que la persona conoce
    # el proyecto, no el nombre interno del paquete.
    if ($NombreSugerido) { return $NombreSugerido }
    foreach ($archivo in @('package.json', 'pyproject.toml', 'composer.json')) {
        $rutaArchivo = Join-Path $Ruta $archivo
        if (Test-Path $rutaArchivo) {
            try {
                $texto = Get-Content -LiteralPath $rutaArchivo -Raw
                if ($archivo -eq 'package.json') {
                    $json = $texto | ConvertFrom-Json
                    if ($json.name) { return $json.name }
                } else {
                    $m = [regex]::Match($texto, '(?m)^\s*name\s*=\s*"([^"]+)"')
                    if ($m.Success) { return $m.Groups[1].Value }
                }
            } catch { }
        }
    }
    $m = Get-ChildItem -LiteralPath $Ruta -Filter '*.csproj' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($m) { return [System.IO.Path]::GetFileNameWithoutExtension($m.Name) }
    $p = Get-ChildItem -LiteralPath $Ruta -Filter '*.psd1' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { return [System.IO.Path]::GetFileNameWithoutExtension($p.Name) }
    return [System.IO.Path]::GetFileName($Ruta.TrimEnd('/\'))
}

function Get-CarpetaModulo {
    # Determina la carpeta de primer nivel a la que pertenece un archivo,
    # relativa a la raiz del proyecto. Es la unidad del diagrama de componentes.
    param(
        [string]$RutaRaiz,
        [string]$RutaArchivo
    )
    $rel = $RutaArchivo.Substring($RutaRaiz.Length).TrimStart('/','\')
    $partes = $rel -split '[\\/]'
    if ($partes.Count -le 1) { return '(raiz)' }
    $primera = $partes[0]
    # Si el primer nivel es un contenedor tipico de codigo, se usa el segundo.
    $contenedores = @('src', 'app', 'lib', 'source', 'code', 'backend', 'frontend', 'api', 'server', 'client', 'web', 'core')
    if (($contenedores -contains $primera.ToLower()) -and $partes.Count -gt 2) {
        return "$primera/$($partes[1])"
    }
    return $primera
}

function Get-EstereotipoComponente {
    # Clasifica una carpeta en el estereotipo UML que le corresponde.
    param([string]$Nombre, [string]$LenguajePrincipal)
    $n = $Nombre.ToLower()
    $ultimo = ($n -split '[\\/]' | Select-Object -Last 1)
    if ($n -match 'test|spec|prueba|pester') { return 'test' }
    if ($n -match 'database|db|migrat|model|entidad|entity|schema') { return 'database' }
    if ($n -match 'api|route|endpoint|controller|servicio|service|handler|server') { return 'service' }
    if ($n -match '\bui\b|view|vista|front|css|style|asset|public|static|template|component|page|xaml') { return 'interface' }
    if ($n -match 'util|helper|common|shared|lib|core|config|function|tool|script') { return 'library' }
    if ($LenguajePrincipal -eq 'SQL') { return 'database' }
    if ($LenguajePrincipal -eq 'HTML' -or $LenguajePrincipal -eq 'CSS' -or
        $LenguajePrincipal -eq 'Razor' -or $LenguajePrincipal -eq 'EJS' -or
        $LenguajePrincipal -eq 'Vue' -or $LenguajePrincipal -eq 'Svelte' -or
        $LenguajePrincipal -eq 'Handlebars' -or $LenguajePrincipal -eq 'Pug') { return 'interface' }
    if ($LenguajePrincipal -eq 'Terraform') { return 'deployment' }
    if ($LenguajePrincipal -eq 'Jupyter') { return 'application' }
    if ($LenguajePrincipal -eq 'PowerShell' -or $LenguajePrincipal -eq 'Shell' -or
        $LenguajePrincipal -eq 'Batch') { return 'library' }
    return 'application'
}

function Get-DependenciaExterna {
    # Extrae las dependencias de terceros declaradas por el proyecto.
    param([string]$Ruta)
    $deps = New-Object System.Collections.ArrayList

    $pkg = Join-Path $Ruta 'package.json'
    if (Test-Path $pkg) {
        try {
            $json = Get-Content -LiteralPath $pkg -Raw | ConvertFrom-Json
            foreach ($bloque in @('dependencies', 'devDependencies')) {
                $obj = $json.$bloque
                if ($obj) {
                    foreach ($p in $obj.PSObject.Properties) {
                        $null = $deps.Add([pscustomobject]@{
                            Nombre = $p.Name; Version = [string]$p.Value
                            Ecosistema = 'npm'; Ambito = $bloque
                        })
                    }
                }
            }
        } catch { }
    }

    $req = Join-Path $Ruta 'requirements.txt'
    if (Test-Path $req) {
        foreach ($linea in (Get-Content -LiteralPath $req)) {
            $l = $linea.Trim()
            if (-not $l -or $l.StartsWith('#')) { continue }
            $m = [regex]::Match($l, '^([A-Za-z0-9_\.\-]+)\s*(.*)$')
            if ($m.Success) {
                $null = $deps.Add([pscustomobject]@{
                    Nombre = $m.Groups[1].Value; Version = $m.Groups[2].Value.Trim()
                    Ecosistema = 'pip'; Ambito = 'dependencies'
                })
            }
        }
    }

    $pyproj = Join-Path $Ruta 'pyproject.toml'
    if (Test-Path $pyproj) {
        $texto = Get-Content -LiteralPath $pyproj -Raw
        foreach ($m in [regex]::Matches($texto, '"([A-Za-z0-9_\.\-]+)\s*([><=~!]*[^"]*)"')) {
            $null = $deps.Add([pscustomobject]@{
                Nombre = $m.Groups[1].Value; Version = $m.Groups[2].Value.Trim()
                Ecosistema = 'pip'; Ambito = 'dependencies'
            })
        }
    }

    $comp = Join-Path $Ruta 'composer.json'
    if (Test-Path $comp) {
        try {
            $json = Get-Content -LiteralPath $comp -Raw | ConvertFrom-Json
            if ($json.require) {
                foreach ($p in $json.require.PSObject.Properties) {
                    $null = $deps.Add([pscustomobject]@{
                        Nombre = $p.Name; Version = [string]$p.Value
                        Ecosistema = 'composer'; Ambito = 'require'
                    })
                }
            }
        } catch { }
    }

    $gomod = Join-Path $Ruta 'go.mod'
    if (Test-Path $gomod) {
        foreach ($linea in (Get-Content -LiteralPath $gomod)) {
            $m = [regex]::Match($linea.Trim(), '^([a-z0-9\.\-/]+\.[a-z]{2,}[^\s]*)\s+(v[^\s]+)$')
            if ($m.Success) {
                $null = $deps.Add([pscustomobject]@{
                    Nombre = $m.Groups[1].Value; Version = $m.Groups[2].Value
                    Ecosistema = 'go'; Ambito = 'require'
                })
            }
        }
    }

    $proyectos = Get-ChildItem -LiteralPath $Ruta -Filter '*.csproj' -Recurse -ErrorAction SilentlyContinue -Depth 3 |
        Where-Object { $_.FullName -notmatch '[\\/](bin|obj)[\\/]' }
    foreach ($proj in $proyectos) {
        try {
            [xml]$xml = Get-Content -LiteralPath $proj.FullName -Raw
            foreach ($ref in $xml.SelectNodes('//PackageReference')) {
                $nombre = $ref.GetAttribute('Include')
                if (-not $nombre) { $nombre = $ref.GetAttribute('Update') }
                if (-not $nombre) { continue }
                $null = $deps.Add([pscustomobject]@{
                    Nombre = $nombre; Version = $ref.GetAttribute('Version')
                    Ecosistema = 'nuget'; Ambito = 'dependencies'
                })
            }
        } catch { }
    }

    return $deps
}

function Test-ArchivoAndamiaje {
    # Archivos de declaracion de tipos, de configuracion de herramientas y de
    # envoltorio de build. No son modulos del sistema: en un proyecto Next.js,
    # next-env.d.ts, next.config.ts y vitest.config.ts creaban un componente
    # "(raiz)" que no representa nada del dominio, y en un proyecto Gradle los
    # gradlew/build.gradle.kts hacian lo mismo.
    param([string]$NombreArchivo)
    if ($NombreArchivo -match '\.d\.ts$') { return $true }
    if ($NombreArchivo -match '\.config\.(ts|js|mjs|cjs|json)$') { return $true }
    # Envoltorios de Maven y Gradle.
    if ($NombreArchivo -in @('gradlew', 'gradlew.bat', 'mvnw', 'mvnw.cmd')) { return $true }
    # Scripts de build del proyecto.
    if ($NombreArchivo -match '^(build|settings)\.gradle(\.kts)?$') { return $true }
    if ($NombreArchivo -in @('vite.config.ts', 'vitest.config.ts', 'jest.config.js',
                             'next.config.ts', 'next.config.js', 'tailwind.config.js',
                             'postcss.config.js', 'webpack.config.js', 'rollup.config.js')) { return $true }
    return $false
}

function Test-CarpetaDeConfiguracion {
    # Carpetas de configuracion, metadatos o despliegue del repositorio.
    # Su contenido (workflows, portadas del sitio, devcontainers) no son
    # modulos del sistema y no deben formar componentes.
    param([string]$Nombre)
    return $Nombre -in @('.github', '.devcontainer', '.vscode', '.idea', '.gitlab',
                         '.circleci', '.husky', '.azure', '.sonarqube', '.agents', '.skill', 'doc', 'docs', 'Base', 'Documentos', 'media')
}

function Get-Componentes {
    # Agrupa los archivos de codigo por carpeta de modulo y calcula sus metricas.
    # Las carpetas sin codigo fuente (solo configuracion o documentacion)
    # no forman componente.
    param([string]$Ruta, [array]$Archivos)
    $grupos = @{}
    foreach ($a in $Archivos) {
        $lenguaje = Get-LenguajeDeArchivo $a.Name
        if (-not $lenguaje) { continue }
        if ($script:LenguajesCodigo -notcontains $lenguaje) { continue }
        if (Test-ArchivoAndamiaje $a.Name) { continue }
        $modulo = Get-CarpetaModulo -RutaRaiz $Ruta -RutaArchivo $a.FullName
        # Los archivos dentro de una carpeta de configuracion del repositorio
        # no forman componente (workflows, portada del sitio, devcontainer).
        $primeraCarpeta = ($modulo -split '[\\/]')[0]
        if (Test-CarpetaDeConfiguracion $primeraCarpeta) { continue }
        if (-not $grupos.ContainsKey($modulo)) {
            $grupos[$modulo] = [pscustomobject]@{
                Nombre = $modulo
                Archivos = New-Object System.Collections.ArrayList
                Lenguajes = @{}
                Lineas = 0
            }
        }
        $g = $grupos[$modulo]
        $null = $g.Archivos.Add($a.FullName)
        if ($g.Lenguajes.ContainsKey($lenguaje)) { $g.Lenguajes[$lenguaje]++ } else { $g.Lenguajes[$lenguaje] = 1 }
        try {
            $g.Lineas += (Get-Content -LiteralPath $a.FullName -ErrorAction Stop | Measure-Object -Line).Lines
        } catch { }
    }

    # Los componentes se ordenan por cantidad de lineas: el nucleo del sistema
    # primero, para que la numeracion C1, C2... sea estable y legible.
    $ordenados = $grupos.Keys | Sort-Object { -$grupos[$_].Lineas }, { $_ }

    $componentes = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($clave in $ordenados) {
        $i++
        $g = $grupos[$clave]
        $lenguajePrincipal = ($g.Lenguajes.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1).Key
        $null = $componentes.Add([pscustomobject]@{
            Id = "C$i"
            Nombre = $g.Nombre
            Estereotipo = Get-EstereotipoComponente -Nombre $g.Nombre -LenguajePrincipal $lenguajePrincipal
            Lenguaje = $lenguajePrincipal
            Archivos = $g.Archivos.Count
            Lineas = $g.Lineas
            RutasArchivo = $g.Archivos
        })
    }
    return $componentes
}

function Get-ImportsDeArchivo {
    # Extrae las rutas importadas por un archivo (relativas y de paquete).
    param([string]$RutaArchivo, [string]$Lenguaje)
    $imports = New-Object System.Collections.ArrayList
    try { $texto = Get-Content -LiteralPath $RutaArchivo -Raw -ErrorAction Stop } catch { return $imports }
    if (-not $texto) { return $imports }

    $patrones = switch ($Lenguaje) {
        { $_ -in 'JavaScript', 'TypeScript' } {
            @(
                "import\s+(?:[\w\*\{\}\s,]+)\s+from\s+['""]([^'""]+)['""]",
                "import\s+['""]([^'""]+)['""]",
                "require\(\s*['""]([^'""]+)['""]\s*\)",
                "from\s+['""]([^'""]+)['""]"
            )
        }
        'Python' {
            @(
                "(?m)^\s*from\s+([\w\.]+)\s+import",
                "(?m)^\s*import\s+([\w\.]+)"
            )
        }
        'C#' {
            @(
                "(?m)^\s*using\s+([\w\.]+)\s*;",
                "ProjectReference\s+Include=""([^""]+)"""
            )
        }
        'Java'  { @("(?m)^\s*import\s+([\w\.\*]+)\s*;") }
        'Go'    { @('"([\w\.\-/]+)"') }
        'PHP'   { @("(?:require|include)(?:_once)?\s*\(?\s*['""]([^'""]+)['""]") }
        'PowerShell' {
            @(
                "(?m)^\s*\.\s+['""]?([^\s'""]+\.ps1)",
                "(?m)^\s*\.\s+\(Join-Path\s+\S+\s+['""]([^'""]+\.ps1)['""]\)",
                "(?m)^\s*Import-Module\s+['""]?([^\s'""]+)",
                "(?m)^\s*using\s+module\s+([^\s]+)"
            )
        }
        'Terraform' {
            @(
                "(?m)^\s*source\s*=\s*""([^""]+)""",
                "(?m)^\s*source\s*=\s*'([^']+)'"
            )
        }
        'Razor'  { @("(?m)^\s*@(?:using|model|inject)\s+([\w\.]+)") }
        'Dart'   { @("(?m)^\s*import\s+['""]([^'""]+)['""]") }
        'Gradle' { @("(?m)^\s*(?:implementation|api|compile)\s+['""]([^'""]+)['""]") }
        'Batch'  { @("(?im)^\s*call\s+['""]?([^\s'""]+\.(?:bat|cmd))") }
        default { @() }
    }

    foreach ($patron in $patrones) {
        foreach ($m in [regex]::Matches($texto, $patron)) {
            $valor = $m.Groups[1].Value.Trim()
            if ($valor) { $null = $imports.Add($valor) }
        }
    }
    return ($imports | Select-Object -Unique)
}

function Get-MapaModulos {
    # Mapa ruta-dotada -> id de componente, para resolver los imports de Python.
    # app/modelos/pedido.py produce las claves "app.modelos.pedido" y "app.modelos".
    param([string]$Ruta, [array]$Componentes)
    $mapa = @{}
    foreach ($c in $Componentes) {
        foreach ($archivo in $c.RutasArchivo) {
            $ext = [System.IO.Path]::GetExtension($archivo).ToLower()
            if ($ext -notin @('.py', '.js', '.ts', '.mjs', '.cjs')) { continue }
            $rel = $archivo.Substring($Ruta.Length).TrimStart('/','\')
            $sinExt = [System.IO.Path]::ChangeExtension($rel, $null).TrimEnd('.')
            $dotado = ($sinExt -replace '[\\/]', '.')
            if (-not $mapa.ContainsKey($dotado)) { $mapa[$dotado] = $c.Id }
            # El paquete contenedor tambien resuelve al mismo componente.
            $padre = ($dotado -split '\.' | Select-Object -SkipLast 1) -join '.'
            if ($padre -and -not $mapa.ContainsKey($padre)) { $mapa[$padre] = $c.Id }
        }
    }
    return $mapa
}

function Get-NamespacesDeclarados {
    # Mapa namespace -> id de componente, para resolver los "using" de C#/Java.
    param([array]$Componentes)
    $mapa = @{}
    foreach ($c in $Componentes) {
        foreach ($archivo in $c.RutasArchivo) {
            $ext = [System.IO.Path]::GetExtension($archivo).ToLower()
            if ($ext -notin @('.cs', '.java', '.kt')) { continue }
            try { $texto = Get-Content -LiteralPath $archivo -Raw -ErrorAction Stop } catch { continue }
            foreach ($m in [regex]::Matches($texto, '(?m)^\s*namespace\s+([\w\.]+)')) {
                $ns = $m.Groups[1].Value
                if (-not $mapa.ContainsKey($ns)) { $mapa[$ns] = $c.Id }
            }
        }
    }
    return $mapa
}

function Get-DependenciasInternas {
    # Construye las dependencias entre componentes a partir de los imports.
    param([string]$Ruta, [array]$Componentes, [array]$Externas = @())
    $deps = New-Object System.Collections.ArrayList
    $vistas = @{}

    $porArchivo = @{}
    foreach ($c in $Componentes) {
        foreach ($archivo in $c.RutasArchivo) {
            $claveArchivo = $null
            try { $claveArchivo = [System.IO.Path]::GetFullPath($archivo) } catch { }
            if ($claveArchivo) { $porArchivo[$claveArchivo] = $c }
        }
    }
    $namespaces = Get-NamespacesDeclarados -Componentes $Componentes
    $modulos = Get-MapaModulos -Ruta $Ruta -Componentes $Componentes

    foreach ($c in $Componentes) {
        foreach ($archivo in $c.RutasArchivo) {
            $lenguajeArchivo=Get-LenguajeDeArchivo $archivo
            foreach ($imp in (Get-ImportsDeArchivo -RutaArchivo $archivo -Lenguaje $lenguajeArchivo)) {
                $destino = $null
                # Una subruta npm pertenece al paquete declarado, tambien en @scope/pkg.
                if ($lenguajeArchivo -in @('JavaScript','TypeScript')) {
                    $paquete = ($imp -split '/')[0]
                    if ($imp.StartsWith('@')) { $paquete = (($imp -split '/') | Select-Object -First 2) -join '/' }
                    if ($Externas -contains $paquete) { continue }
                }
                # Join-Path con variable de directorio y nombre literal: solo
                # resolver si existe un unico archivo con ese nombre. No evaluar expresiones.
                if ($lenguajeArchivo -eq 'PowerShell' -and $imp -match '^[\w.-]+\.ps1$') {
                    $coincidencias=@($porArchivo.Keys | Where-Object { [IO.Path]::GetFileName($_) -eq $imp })
                    if ($coincidencias.Count -eq 1) { $destino=$porArchivo[$coincidencias[0]] }
                }

                # 1) Import relativo (./ , ../) o referencia entre proyectos.
                #    En PowerShell tambien son rutas relativas las que empiezan
                #    por $PSScriptRoot o llevan separador de carpeta.
                $esRelativo = $imp.StartsWith('.') -or $imp.StartsWith('$PSScriptRoot')
                if ($lenguajeArchivo -eq 'PowerShell' -and ($imp -match '[\\/]')) { $esRelativo = $true }
                if ($esRelativo) {
                    $limpio = $imp -replace '^\$PSScriptRoot', '.'
                    $base = Split-Path -Parent $archivo
                    # Un import puede contener caracteres que no forman una ruta
                    # valida (dos puntos de $env:VAR, comillas, |, *, ?...).
                    # GetFullPath lanza excepcion terminante con ellos; ese import
                    # simplemente no apunta a ningun componente y se ignora.
                    $resuelto = $null
                    try { $resuelto = [System.IO.Path]::GetFullPath((Join-Path $base $limpio)) } catch { }
                    if ($resuelto) {
                        $candidatos = @(
                            $resuelto, "$resuelto.js", "$resuelto.ts", "$resuelto.py",
                            "$resuelto.cs", "$resuelto/index.js", "$resuelto/index.ts",
                            "$resuelto/__init__.py"
                        )
                        foreach ($cand in $candidatos) {
                            $clave = $null
                            try { $clave = [System.IO.Path]::GetFullPath($cand) } catch { }
                            if ($clave -and $porArchivo.ContainsKey($clave)) { $destino = $porArchivo[$clave]; break }
                        }
                        if (-not $destino) {
                            foreach ($clave in $porArchivo.Keys) {
                                $prefijo = $resuelto.TrimEnd('/','\') + [IO.Path]::DirectorySeparatorChar
                                if ($clave.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { $destino = $porArchivo[$clave]; break }
                            }
                        }
                    }
                }

                # 2) Namespace declarado por otro componente (C#/Java).
                if (-not $destino) {
                    if ($namespaces.ContainsKey($imp)) {
                        $destino = $Componentes | Where-Object { $_.Id -eq $namespaces[$imp] } | Select-Object -First 1
                    } else {
                        # El using puede apuntar a un namespace padre o hijo.
                        foreach ($ns in $namespaces.Keys) {
                            if ($ns.StartsWith("$imp.") -or $imp.StartsWith("$ns.")) {
                                $destino = $Componentes | Where-Object { $_.Id -eq $namespaces[$ns] } | Select-Object -First 1
                                break
                            }
                        }
                    }
                }

                # 3) Modulo dotado del proyecto (Python, y paquetes JS/TS).
                if (-not $destino -and $Externas -notcontains $imp) {
                    if ($modulos.ContainsKey($imp)) {
                        $destino = $Componentes | Where-Object { $_.Id -eq $modulos[$imp] } | Select-Object -First 1
                    } else {
                        # Un import puede apuntar a un modulo mas profundo del paquete.
                        foreach ($clave in $modulos.Keys) {
                            if ($clave.StartsWith("$imp.")) {
                                $destino = $Componentes | Where-Object { $_.Id -eq $modulos[$clave] } | Select-Object -First 1
                                break
                            }
                        }
                    }
                }

                # 4) Modulo del mismo nombre en otra carpeta (paquetes JS).
                #    Se exige que el import no sea un paquete externo declarado
                #    en el manifiesto: sin esta guarda, "import 'next'" se
                #    emparejaba con un componente llamado igual solo por
                #    coincidencia de nombre.
                if (-not $destino -and $Externas -notcontains $imp) {
                    $raiz = ($imp -split '[\./]' | Where-Object { $_ } | Select-Object -First 1)
                    if ($raiz) {
                        foreach ($otro in $Componentes) {
                            if ($otro.Id -eq $c.Id) { continue }
                            $nombreModulo = ($otro.Nombre -split '[\\/]' | Select-Object -Last 1)
                            if ($nombreModulo -eq $raiz) { $destino = $otro; break }
                        }
                    }
                }

                if ($destino -and $destino.Id -ne $c.Id) {
                    $clave = "$($c.Id)->$($destino.Id)"
                    if (-not $vistas.ContainsKey($clave)) {
                        $vistas[$clave] = $true
                        $null = $deps.Add([pscustomobject]@{
                            Origen = $c.Id; Destino = $destino.Id; Detalle = $imp
                        })
                    }
                }
            }
        }
    }
    return $deps
}

function Get-CiclosDependencia {
    # Detecta ciclos en el grafo de dependencias entre componentes (DFS).
    param([array]$Componentes, [array]$Dependencias)
    $adyacencia = @{}
    foreach ($c in $Componentes) { $adyacencia[$c.Id] = New-Object System.Collections.ArrayList }
    foreach ($d in $Dependencias) { $null = $adyacencia[$d.Origen].Add($d.Destino) }

    $ciclos = New-Object System.Collections.ArrayList
    $estado = @{}   # 0 = no visitado, 1 = en pila, 2 = terminado
    foreach ($c in $Componentes) { $estado[$c.Id] = 0 }
    $pila = New-Object System.Collections.ArrayList

    function Visitar($id) {
        $estado[$id] = 1
        $null = $pila.Add($id)
        foreach ($vecino in $adyacencia[$id]) {
            if ($estado[$vecino] -eq 1) {
                $idx = $pila.IndexOf($vecino)
                if ($idx -ge 0) {
                    $ciclo = @($pila[$idx..($pila.Count - 1)]) + $vecino
                    $null = $ciclos.Add(($ciclo -join ' -> '))
                }
            } elseif ($estado[$vecino] -eq 0) {
                Visitar $vecino
            }
        }
        $null = $pila.RemoveAt($pila.Count - 1)
        $estado[$id] = 2
    }

    foreach ($c in $Componentes) {
        if ($estado[$c.Id] -eq 0) { Visitar $c.Id }
    }
    return ($ciclos | Select-Object -Unique)
}

function Get-NivelesDependencia {
    # Agrupa los componentes por profundidad de dependencia.
    # Nivel 0 = no depende de ningun otro componente (capa base).
    # Nivel n = depende de al menos uno del nivel n-1.
    param([array]$Componentes, [array]$Dependencias)

    $adyacencia = @{}
    foreach ($c in $Componentes) { $adyacencia[$c.Id] = New-Object System.Collections.ArrayList }
    foreach ($d in $Dependencias) { $null = $adyacencia[$d.Origen].Add($d.Destino) }

    $nivel = @{}
    $enCurso = @{}

    function CalcularNivel($id) {
        if ($nivel.ContainsKey($id)) { return $nivel[$id] }
        # Guarda contra ciclos: si ya se esta calculando, se corta en 0.
        if ($enCurso.ContainsKey($id)) { return 0 }
        $enCurso[$id] = $true
        $max = -1
        foreach ($dep in $adyacencia[$id]) {
            $n = CalcularNivel $dep
            if ($n -gt $max) { $max = $n }
        }
        $enCurso.Remove($id)
        $resultado = if ($max -lt 0) { 0 } else { $max + 1 }
        $nivel[$id] = $resultado
        return $resultado
    }

    foreach ($c in $Componentes) { $null = CalcularNivel $c.Id }
    return $nivel
}

function Invoke-AnalisisProyecto {
    # Punto de entrada: analiza el proyecto y devuelve el modelo completo.
    param([string]$Ruta, [string]$NombreSugerido)

    if (-not (Test-Path -LiteralPath $Ruta -PathType Container)) { throw 'La ruta debe ser una carpeta existente.' }
    $Ruta = (Resolve-Path -LiteralPath $Ruta -ErrorAction Stop).Path
    $archivos = @(Get-ArchivosProyecto -Ruta $Ruta)
    $tipos = @(Get-TipoProyecto -Ruta $Ruta -Archivos $archivos)
    $componentes = @(Get-Componentes -Ruta $Ruta -Archivos $archivos)
    $externas = @(Get-DependenciaExterna -Ruta $Ruta)
    $nombresExternos = @($externas | ForEach-Object { $_.Nombre })
    $dependencias = @(Get-DependenciasInternas -Ruta $Ruta -Componentes $componentes -Externas $nombresExternos)
    $ciclos = @(Get-CiclosDependencia -Componentes $componentes -Dependencias $dependencias)
    $niveles = Get-NivelesDependencia -Componentes $componentes -Dependencias $dependencias

    $totalLineas = 0
    foreach ($c in $componentes) { $totalLineas += $c.Lineas }

    return [pscustomobject]@{
        Nombre        = Get-NombreProyecto -Ruta $Ruta -NombreSugerido $NombreSugerido
        Ruta          = $Ruta
        Tipos         = @($tipos)
        Componentes   = @($componentes)
        Dependencias  = @($dependencias)
        Externas      = @($externas)
        Ciclos        = @($ciclos)
        Niveles       = $niveles
        TotalArchivos = @($archivos).Count
        TotalLineas   = $totalLineas
    }
}
