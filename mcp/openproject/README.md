# MCP de OpenProject

Servidor MCP local para la API v3 de OpenProject. Permite que Claude Code o Codex consulten proyectos
y tareas, validen y creen work packages, comenten y suban evidencias.

Requisitos: **Windows**, **Node.js 22+** y PowerShell. SDK oficial MCP 2.3.1.

## Instalación (una vez por persona)

```powershell
powershell -ExecutionPolicy Bypass -File .\mcp\openproject\install.ps1 -Url https://openproject.tu-empresa.com
```

El instalador:

1. Verifica Node.js 22+ y ejecuta `npm ci`.
2. Pide tu **token API** con entrada oculta (OpenProject: **Mi cuenta → Tokens de acceso → API**).
   Usa la credencial API, no tu contraseña.
3. Comprueba la conexión autenticada.
4. Registra el servidor `openproject` en Claude Code y en Codex, si están instalados.

| Opción | Uso |
|---|---|
| `-Url https://…` | Tu instancia de OpenProject (solo el origen HTTPS). Si falta, la pregunta |
| `-Agent claude\|codex\|all\|none` | Dónde registrarlo (por defecto `all`) |
| `-ClaudeMode http\|stdio` | Claude Code: un solo proceso compartido (por defecto) o uno por sesión |
| `-Port 7071` | Puerto local del modo compartido |
| `-ResetCredential` | Reemplaza el token guardado |

Abre una sesión **nueva** del agente después de instalar. Prueba: «Usa OpenProject para mostrar mis proyectos».

## Un solo proceso para todas las sesiones

Con varias sesiones de Claude Code abiertas, el modo stdio levanta un proceso de Node por sesión. Por
eso, en Claude Code el instalador usa por defecto el **modo compartido**:

- Una tarea programada (`\ia-dev-kit\OpenProject MCP`) ejecuta `launch.ps1 -Http` al iniciar sesión
  en Windows. Si el puerto ya escucha, no arranca otro: es idempotente.
- Todas las sesiones se conectan a `http://127.0.0.1:7071/mcp`.
- Defensas: escucha solo en `127.0.0.1`, valida Host y Origin (contra DNS rebinding) y exige un
  token local (`Authorization: Bearer …`) generado al instalar. Ese token no es la API key de OpenProject.
- Detenerlo: `powershell -NoProfile -File .\mcp\openproject\launch.ps1 -Stop`.
- Log: `%LOCALAPPDATA%\OpenProjectMcp\http.log`.

Si no se puede crear la tarea programada, el instalador registra el modo stdio y lo avisa. Codex
siempre usa stdio.

## Seguridad de la credencial

- El token se guarda cifrado con **DPAPI** (ámbito del usuario actual) en
  `%LOCALAPPDATA%\OpenProjectMcp\credentials.json`, en una carpeta restringida al usuario con `icacls`.
- El lanzador entrega el token al proceso Node por variable de entorno y la borra. El token nunca se
  escribe en la configuración de Claude Code o Codex ni en este repositorio.
- **Nunca pegues el token en el chat**: escríbelo solo en el prompt oculto del instalador.
- Para retirar la credencial, borra `credentials.json`. Para retirar la integración:
  `claude mcp remove openproject --scope user`, `codex mcp remove openproject` y borra la tarea programada.

## Qué hace el cliente

- Solo acepta rutas `/api/v3/...` relativas y no sigue redirecciones (salvo adjuntos, una vez, sin credenciales).
- Limita las respuestas a 2 MB y los adjuntos a 10 MB, con timeout de 30 s.
- No reintenta escrituras y exige `lockVersion` al actualizar.
- Los permisos son los de tu usuario de OpenProject.

## Herramientas

| Herramienta | Uso |
|---|---|
| `openproject_me` | Comprobar el usuario autenticado |
| `openproject_list_projects` | Proyectos, con paginación |
| `openproject_list_work_packages` | Tareas, con filtros y orden de la API v3 |
| `openproject_get_work_package` | Detalle y `lockVersion` |
| `openproject_api_get` | Otros recursos de la API v3: tipos, usuarios, esquemas, actividades |
| `openproject_get_attachment` | Descargar un adjunto (imágenes como imagen, texto/JSON como texto) |
| `openproject_add_attachment` | Subir png/jpg/gif/webp/pdf/xlsx (máx. 10 MB) a una tarea |
| `openproject_work_package_form` | Validar un payload sin guardar |
| `openproject_create_work_package` | Crear una tarea |
| `openproject_update_work_package` | Actualizar con `lockVersion` |
| `openproject_add_comment` | Comentar una tarea |

## Desarrollo

```powershell
cd mcp/openproject
npm ci
npm test
```
