#!/usr/bin/env bash
# PreToolUse: bloquea acciones que la política pide que decida una persona.
# Lee el JSON del evento por stdin. No depende de jq: busca patrones en el texto crudo,
# así que es una segunda barrera, no la única. La primera son las reglas de policy/.
# Salir con 2 bloquea la acción y el mensaje de stderr le llega al agente.

input="$(cat)"

block() {
  echo "Bloqueado por guardrails: $1" >&2
  exit 2
}

# Herramienta que se va a usar.
tool="$(printf '%s' "$input" | grep -o '"tool_name"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')"

case "$tool" in
  Read|Edit|Write)
    path="$(printf '%s' "$input" | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')"
    case "$path" in
      *.env.example|*.env.sample|*.env.template) exit 0 ;;
      */.env|*\\.env|.env|*/.env.*|*\\.env.*|.env.*) block "archivo de variables de entorno ($path). Pide al humano el valor que necesitas." ;;
      *.pem|*.key|*.pfx|*.p12|*id_rsa*|*id_ed25519*) block "llave o certificado privado ($path)." ;;
      */.aws/credentials|*\\.aws\\credentials|*/.ssh/*|*\\.ssh\\*) block "credenciales del sistema ($path)." ;;
    esac
    ;;
  Bash|PowerShell)
    cmd="$(printf '%s' "$input" | grep -o '"command"[[:space:]]*:[[:space:]]*"\([^"\\]\|\\.\)*"' | head -1)"
    # Push forzado o directo a ramas principales.
    if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+push([^|;&]*)(--force|[[:space:]]-f([[:space:]]|$|\\))'; then
      block "git push forzado. Si de verdad hace falta, que lo ejecute una persona."
    fi
    if printf '%s' "$cmd" | grep -Eq 'git[[:space:]]+push[^|;&]*[[:space:]:](main|master|develop|developqa|release[^[:space:]]*|production|prod)([[:space:]"]|$)'; then
      block "push directo a una rama principal. Sube una rama de trabajo y abre un PR."
    fi
    # Leer secretos desde la terminal.
    if printf '%s' "$cmd" | grep -Eq '(cat|type|Get-Content|gc|less|more|head|tail)[[:space:]]+[^|;&]*\.env([[:space:]"]|$|\.[a-z]+)' \
       && ! printf '%s' "$cmd" | grep -Eq '\.env\.(example|sample|template)'; then
      block "leer un archivo .env desde la terminal."
    fi
    # Leer credenciales guardadas por otro camino que no sea "secret run".
    if printf '%s' "$cmd" | grep -Eqi 'CredRead|IaDevKitCred|Get-StoredCredential|PasswordVault|Get-Secret[[:space:]]|ProtectedData\]::Unprotect'; then
      block "leer credenciales guardadas. Usa 'secret run VAR=nombre -- comando' para pasarlas a un proceso sin verlas."
    fi
    # Borrados masivos.
    if printf '%s' "$cmd" | grep -Eq 'rm[[:space:]]+-[a-zA-Z]*r[a-zA-Z]*f?[[:space:]]+(/|~|\$HOME|\*|\.)([[:space:]"]|$)|Remove-Item[^|;&]*-Recurse[^|;&]*[[:space:]](C:\\\\|\\\\|/|~)([[:space:]"]|$)'; then
      block "borrado masivo."
    fi
    # Infraestructura: el plan sí, el apply lo ejecuta el pipeline.
    if printf '%s' "$cmd" | grep -Eq 'terraform[[:space:]]+(apply|destroy)|cdk[[:space:]]+(deploy|destroy)|cloudformation[[:space:]]+delete-stack|aws[[:space:]]+[a-z0-9-]+[[:space:]]+(delete|terminate|remove)-'; then
      block "cambio de infraestructura. Genera el plan (terraform plan, cdk diff) y que lo aplique el pipeline."
    fi
    ;;
esac

exit 0
