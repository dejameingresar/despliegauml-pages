# Diccionario de datos

Generado automaticamente desde `app/db/esquema.sql` con `app/db/documentar.ps1`.

Tablas: **7**

## Resumen de tablas

| Tabla | Columnas | Claves foraneas | Descripcion |
| :- | :-: | :-: | :- |
| `usuario` | 2 | 0 | Operador local anonimo; no recopila cuenta ni correo. |
| `lenguaje` | 2 | 0 | Lenguajes observados en componentes analizados. |
| `proyecto` | 2 | 0 | Proyecto identificado por SHA256 de su ruta, sin almacenar ruta absoluta. |
| `analisis` | 12 | 2 | Ciclo de vida de cada ejecucion. |
| `componente` | 8 | 2 | Componentes con su clasificacion UML y metricas. |
| `dependencia` | 4 | 5 | Aristas cuyos extremos pertenecen al mismo analisis. |
| `nodo_despliegue` | 5 | 1 | Nodos inferidos; no certifican infraestructura desplegada. |

## Tabla `usuario`

Operador local anonimo; no recopila cuenta ni correo.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_usuario` | INTEGER | PK | No |  |
| `nombre` | TEXT |  | No |  |

## Tabla `lenguaje`

Lenguajes observados en componentes analizados.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_lenguaje` | INTEGER | PK | No |  |
| `nombre` | TEXT |  | No |  |

## Tabla `proyecto`

Proyecto identificado por SHA256 de su ruta, sin almacenar ruta absoluta.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_proyecto` | TEXT | PK | No |  |
| `nombre` | TEXT |  | No |  |

## Tabla `analisis`

Ciclo de vida de cada ejecucion.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_analisis` | TEXT | PK | No |  |
| `id_proyecto` | TEXT | FK | No |  |
| `id_usuario` | INTEGER | FK | No | `1` |
| `ejecutado_en` | TEXT |  | No |  |
| `estado` | TEXT |  | No |  |
| `duracion_ms` | INTEGER |  | No | `0` |
| `total_archivos` | INTEGER |  | No | `0` |
| `total_lineas` | INTEGER |  | No | `0` |
| `total_componentes` | INTEGER |  | No | `0` |
| `total_nodos` | INTEGER |  | No | `0` |
| `tiene_ciclos` | INTEGER |  | No | `0` |
| `error_tipo` | TEXT |  | Si |  |

**Referencias:**

- `id_proyecto` -> `proyecto.id_proyecto`
- `id_usuario` -> `usuario.id_usuario`

## Tabla `componente`

Componentes con su clasificacion UML y metricas.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_componente` | TEXT | PK | No |  |
| `id_analisis` | TEXT | FK | No |  |
| `id_lenguaje` | INTEGER | FK | No |  |
| `nombre` | TEXT |  | No |  |
| `estereotipo` | TEXT |  | No |  |
| `archivos` | INTEGER |  | No |  |
| `lineas` | INTEGER |  | No |  |
| `nivel` | INTEGER |  | No |  |

**Referencias:**

- `id_analisis` -> `analisis.id_analisis`
- `id_lenguaje` -> `lenguaje.id_lenguaje`

## Tabla `dependencia`

Aristas cuyos extremos pertenecen al mismo analisis.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_dependencia` | INTEGER | PK | No |  |
| `id_analisis` | TEXT | FK | No |  |
| `id_origen` | TEXT | FK | No |  |
| `id_destino` | TEXT | FK | No |  |

**Referencias:**

- `id_analisis` -> `analisis.id_analisis`
- `id_analisis` -> `componente.id_analisis`
- `id_origen` -> `componente.id_componente`
- `id_analisis` -> `componente.id_analisis`
- `id_destino` -> `componente.id_componente`

## Tabla `nodo_despliegue`

Nodos inferidos; no certifican infraestructura desplegada.

| Columna | Tipo | Clave | Nulable | Por omision |
| :- | :- | :-: | :-: | :- |
| `id_nodo` | TEXT | PK | No |  |
| `id_analisis` | TEXT | FK | No |  |
| `nombre` | TEXT |  | No |  |
| `tipo` | TEXT |  | No |  |
| `puertos` | TEXT |  | No |  |

**Referencias:**

- `id_analisis` -> `analisis.id_analisis`

