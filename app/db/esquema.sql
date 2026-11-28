-- Historial SQLite 3 local. Migracion 1 aditiva, atomica e idempotente.
BEGIN IMMEDIATE;
-- Operador local anonimo; no recopila cuenta ni correo.
CREATE TABLE IF NOT EXISTS usuario (
    id_usuario INTEGER PRIMARY KEY,
    nombre TEXT NOT NULL UNIQUE
);
-- Lenguajes observados en componentes analizados.
CREATE TABLE IF NOT EXISTS lenguaje (
    id_lenguaje INTEGER PRIMARY KEY,
    nombre TEXT NOT NULL UNIQUE
);
-- Proyecto identificado por SHA256 de su ruta, sin almacenar ruta absoluta.
CREATE TABLE IF NOT EXISTS proyecto (
    id_proyecto TEXT PRIMARY KEY NOT NULL,
    nombre TEXT NOT NULL
);
-- Ciclo de vida de cada ejecucion.
CREATE TABLE IF NOT EXISTS analisis (
    id_analisis TEXT PRIMARY KEY NOT NULL,
    id_proyecto TEXT NOT NULL,
    id_usuario INTEGER NOT NULL DEFAULT 1,
    ejecutado_en TEXT NOT NULL,
    estado TEXT NOT NULL CHECK (estado IN ('en_curso','completado','error')),
    duracion_ms INTEGER NOT NULL DEFAULT 0 CHECK (duracion_ms >= 0),
    total_archivos INTEGER NOT NULL DEFAULT 0,
    total_lineas INTEGER NOT NULL DEFAULT 0,
    total_componentes INTEGER NOT NULL DEFAULT 0,
    total_nodos INTEGER NOT NULL DEFAULT 0,
    tiene_ciclos INTEGER NOT NULL DEFAULT 0,
    error_tipo TEXT NULL,
    CONSTRAINT fk_analisis_proyecto FOREIGN KEY (id_proyecto) REFERENCES proyecto(id_proyecto),
    CONSTRAINT fk_analisis_usuario FOREIGN KEY (id_usuario) REFERENCES usuario(id_usuario)
);
-- Componentes con su clasificacion UML y metricas.
CREATE TABLE IF NOT EXISTS componente (
    id_componente TEXT PRIMARY KEY NOT NULL,
    id_analisis TEXT NOT NULL,
    id_lenguaje INTEGER NOT NULL,
    nombre TEXT NOT NULL,
    estereotipo TEXT NOT NULL,
    archivos INTEGER NOT NULL,
    lineas INTEGER NOT NULL,
    nivel INTEGER NOT NULL CHECK (nivel >= 0),
    UNIQUE (id_analisis, id_componente),
    CONSTRAINT fk_componente_analisis FOREIGN KEY (id_analisis) REFERENCES analisis(id_analisis),
    CONSTRAINT fk_componente_lenguaje FOREIGN KEY (id_lenguaje) REFERENCES lenguaje(id_lenguaje)
);
-- Aristas cuyos extremos pertenecen al mismo analisis.
CREATE TABLE IF NOT EXISTS dependencia (
    id_dependencia INTEGER PRIMARY KEY,
    id_analisis TEXT NOT NULL,
    id_origen TEXT NOT NULL,
    id_destino TEXT NOT NULL,
    CHECK (id_origen <> id_destino),
    UNIQUE (id_analisis, id_origen, id_destino),
    CONSTRAINT fk_dependencia_analisis FOREIGN KEY (id_analisis) REFERENCES analisis(id_analisis),
    CONSTRAINT fk_dependencia_origen FOREIGN KEY (id_analisis, id_origen) REFERENCES componente(id_analisis, id_componente),
    CONSTRAINT fk_dependencia_destino FOREIGN KEY (id_analisis, id_destino) REFERENCES componente(id_analisis, id_componente)
);
-- Nodos inferidos; no certifican infraestructura desplegada.
CREATE TABLE IF NOT EXISTS nodo_despliegue (
    id_nodo TEXT PRIMARY KEY NOT NULL,
    id_analisis TEXT NOT NULL,
    nombre TEXT NOT NULL,
    tipo TEXT NOT NULL,
    puertos TEXT NOT NULL,
    CONSTRAINT fk_nodo_analisis FOREIGN KEY (id_analisis) REFERENCES analisis(id_analisis)
);
CREATE INDEX IF NOT EXISTS ix_analisis_fecha ON analisis(ejecutado_en);
CREATE INDEX IF NOT EXISTS ix_analisis_proyecto ON analisis(id_proyecto);
CREATE INDEX IF NOT EXISTS ix_componente_analisis ON componente(id_analisis);
CREATE INDEX IF NOT EXISTS ix_dependencia_analisis ON dependencia(id_analisis);
CREATE INDEX IF NOT EXISTS ix_nodo_analisis ON nodo_despliegue(id_analisis);
INSERT OR IGNORE INTO usuario(id_usuario,nombre) VALUES(1,'Operador local');
PRAGMA user_version = 1;
COMMIT;
