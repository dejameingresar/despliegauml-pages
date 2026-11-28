INFORME DE ESTRUCTURA Y DESPLIEGUE
Proyecto: si784-2026-ii-si784-2026-ii-proyecto-group-1
Ruta: D:\a\si784-2026-ii-si784-2026-ii-proyecto-group-1\si784-2026-ii-si784-2026-ii-proyecto-group-1
Tecnologias: Terraform, PowerShell, SQL, Frontend web
Archivos: 166 | Lineas: 14245

COMPONENTES (8)
  C8  (raiz)  [library]  nivel=0  1 archivos, 3 lineas
  C5  app  [library]  nivel=0  2 archivos, 398 lineas
  C7  app/db  [database]  nivel=0  3 archivos, 292 lineas
  C2  app/lib  [library]  nivel=0  7 archivos, 2478 lineas
  C4  app/tests  [test]  nivel=1  9 archivos, 1055 lineas
  C6  infra  [library]  nivel=0  3 archivos, 330 lineas
  C3  tools  [library]  nivel=0  13 archivos, 1679 lineas
  C1  vscode-extension  [library]  nivel=1  29 archivos, 8010 lineas

DEPENDENCIAS INTERNAS (2)
  vscode-extension -> app/lib  (lib/Analizador.ps1)
  app/tests -> app/lib  (lib/Analizador.ps1)

CICLOS: ninguno

NODOS DE DESPLIEGUE (4)
  N1  Cliente  [device]  SO=Windows / PowerShell (inferido)  puertos=
  N2  Equipo local  [executionEnvironment]  SO=Entorno local (inferido)  puertos=
  N3  Servidor CI/CD  [executionEnvironment]  SO=GitHub Actions  puertos=
  N4  Historial SQLite local  [executionEnvironment]  SO=SQLite local  puertos=

DESTINOS: Equipo local
PIPELINES: calidad-semgrep-snyk.yml, calidad-sonarqube.yml, ci-cd.yml, documentacion.yml, extension.yml, infra-terraform.yml, pages.yml, release.yml
DEPENDENCIAS EXTERNAS (0)

