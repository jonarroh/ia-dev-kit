# Instalación guiada por un agente

Instrucciones para el agente (Claude Code, Codex u otro) que instala ia-dev-kit a pedido de una
persona. Si eres una persona, usa el README.

## Reglas

1. **Pregunta antes de instalar.** Muestra la lista de abajo y pregunta qué quiere: plugins, ckb,
   OpenProject (y la URL de su instancia). No asumas.
2. **Nunca pidas credenciales por el chat.** El instalador de OpenProject y el comando `secret` las
   piden en una ventana aparte. Si la persona pega un token en el chat, dile que lo revoque y genere otro.
3. **No toques nada fuera de lo listado.** Si algo falla, muestra el error tal cual y pregunta.
4. Al terminar, resume qué quedó instalado, qué falló y que hay que abrir una sesión nueva.

## Qué se puede instalar

| Componente | Qué hace | Para quién |
|---|---|---|
| `guardrails` | Bloquea leer secretos, push forzado o a ramas principales, borrados masivos y apply de infraestructura | Todos (recomendado) |
| `client-policy` | Lee `.ai-policy.yml` del repo y aplica la política de IA del cliente | Todos (recomendado) |
| `secrets` | Credenciales con diálogo nativo en el Administrador de credenciales de Windows | Windows |
| `ckb` | Base de conocimiento del proyecto (requiere el binario `ckb`) | Opcional |
| `team` | Equipo de agentes con `/team` (ligero, completo u opcionalmente herdr) | Opcional |
| Permisos base | Reglas allow/ask/deny en `~/.claude/settings.json`, con respaldo | Todos (recomendado) |
| MCP de OpenProject | Consultar y crear tareas en OpenProject | Opcional, Windows con Node.js 22+ |

## Pasos según el agente

Primero clona el repo (o `git pull` si ya existe):

```bash
git clone https://github.com/__OWNER__/ia-dev-kit ~/ia-dev-kit
```

### Claude Code en Windows

```powershell
powershell -ExecutionPolicy Bypass -File ~/ia-dev-kit/install/install.ps1 -Plugins guardrails,client-policy,secrets,team -WithCkb -WithOpenProject -OpenProjectUrl https://openproject.tu-empresa.com
```

Ajusta `-Plugins` a lo que la persona eligió; quita `-WithCkb` o `-WithOpenProject` si no los quiere.

El instalador de OpenProject abre un prompt oculto para el token: avísale a la persona que lo
escriba ahí. Si el comando corre sin consola interactiva, dile que ejecute ella misma
`mcp/openproject/install.ps1` en una terminal.

### Claude Code en macOS o Linux

```bash
~/ia-dev-kit/install/install.sh --plugins guardrails,client-policy,team
```

`secrets` y OpenProject son solo para Windows.

### Codex

Codex no usa los plugins de Claude Code. Lo que sí aplica:

1. **OpenProject:** `powershell -ExecutionPolicy Bypass -File ~/ia-dev-kit/mcp/openproject/install.ps1 -Agent codex -Url https://...`
2. **ckb** (si está instalado): `codex mcp add ckb -- ckb mcp --agent codex`
3. **Reglas:** copia la sección "Reglas para el agente" del README al `AGENTS.md` del proyecto o
   al global (`~/.codex/AGENTS.md`), si la persona está de acuerdo.
4. **secret** funciona desde cualquier terminal: `~/ia-dev-kit/plugins/secrets/bin/secret`.

### Otros agentes

Registra los MCP (ckb y OpenProject) con el mecanismo de ese agente y agrega las reglas del README
a su archivo de instrucciones. Si no sabes cómo, pregúntale a la persona.

## Verificación

- Claude Code: `claude plugin list` debe mostrar los plugins con `@ia-dev-kit`, y `claude mcp list`
  los servidores elegidos.
- OpenProject: `powershell -NoProfile -File ~/ia-dev-kit/mcp/openproject/launch.ps1 -Check`.
- ckb: `ckb --version`.
