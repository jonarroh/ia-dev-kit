---
name: secretos
description: Úsala cuando una tarea necesite una credencial (token de API, contraseña, connection string, llave). Pide el valor con un diálogo nativo de Windows y lo usa sin que pase por el chat ni por la salida que lee el agente.
---

# Credenciales sin pasar por el chat

Nunca le pidas a la persona que pegue una credencial en el chat, y nunca la escribas en un archivo
del repo, en `.env` versionado, en la configuración del agente ni en un comando que imprima su valor.

El comando `secret` (lo trae este plugin y queda en el PATH de la terminal) guarda credenciales en el
**Administrador de credenciales de Windows**. Los nombres van en kebab-case, por ejemplo
`openproject-token` o `cliente-x-db`.

## Pedir una credencial

```bash
secret has openproject-token || secret set openproject-token --prompt "Token API de OpenProject (Mi cuenta → Tokens de acceso)"
```

`set` abre un diálogo encima de la terminal con un campo enmascarado. Avísale a la persona en una
línea que se abrió una ventana para capturar el valor. Si sale con código 3, la persona canceló:
no insistas, pregúntale cómo quiere seguir. Si ya había otro diálogo abierto, set espera a que se cierre (código 4 si pasan 10 minutos) y no abre uno nuevo si mientras tanto se guardó la misma credencial. Para reemplazar un valor existente usa `--force`.

## Usarla

`secret run` pone el valor como variable de entorno **solo** para el proceso que lanza:

```bash
secret run OPENPROJECT_API_KEY=openproject-token -- node server.mjs
secret run DB_PASSWORD=cliente-x-db -- dotnet run --project src/Api
```

- No hay comando para leer el valor: no intentes obtenerlo por otro camino (PowerShell, `cmdkey`,
  la API de Windows). Si una herramienta solo acepta la credencial como argumento, pregúntale a la
  persona cómo prefiere hacerlo.
- No ejecutes comandos que impriman el entorno (`env`, `printenv`, `Get-ChildItem Env:`) dentro de
  `secret run`.
- `secret list` muestra los nombres guardados, sin valores. `secret remove <nombre>` borra uno.

Solo funciona en Windows. En macOS o Linux, dile a la persona que use el llavero de su sistema.
