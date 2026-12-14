#!/usr/bin/env bash
# Opens a herdr workspace with one tab per role, each running a named Claude Code agent
# from the `team` plugin (team:analista, team:backend...). Agents talk through `herdr agent prompt <name>`,
# following protocolo.md next to this script.
# Linux/WSL twin of agent-team.ps1.
set -euo pipefail

usage() { echo "uso: agent-team.sh [--path DIR] [--prefix X] [--roles a,b,c]" >&2; exit 2; }
die() { echo "$*" >&2; exit 1; }

path="$PWD"
prefix=""
roles="analista,backend,frontend,revisor,qa"
while [ $# -gt 0 ]; do
    case "$1" in
        --path) path="${2:?}"; shift 2 ;;
        --prefix) prefix="${2:?}"; shift 2 ;;
        --roles) roles="${2:?}"; shift 2 ;;
        -h|--help) usage ;;
        *) usage ;;
    esac
done

[ "${HERDR_ENV:-}" = 1 ] || die "Ejecuta este script desde una pane de herdr."
command -v jq >/dev/null || die "Falta jq en el PATH."

herdr_json() {
    local out
    out=$(herdr "$@" 2>&1) || die "herdr $* fallo: $out"
    printf '%s' "$out"
}

root=$(cd "$path" && pwd)
if [ -z "$prefix" ]; then
    prefix=$(basename "$root" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')
fi

# Agent names must be unique per herdr server, so the prefix keeps teams of
# different projects apart.
IFS=, read -ra role_list <<< "$roles"
declare -A names
for role in "${role_list[@]}"; do
    name="$prefix-$role"
    [[ "$name" =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || die "Nombre de agente invalido: $name (usa --prefix)."
    case "$role" in analista|backend|frontend|revisor|qa) ;; *) die "Rol desconocido: $role" ;; esac
    names[$role]=$name
done
live=$(herdr_json agent list | jq -r '.result.agents[].name // empty')
for role in "${role_list[@]}"; do
    if grep -qxF "${names[$role]}" <<< "$live"; then
        die "Ya hay un agente vivo llamado ${names[$role]}. Usa otro --prefix."
    fi
done

# Shared board, kept out of git without touching the project's .gitignore.
mkdir -p "$root/.team"
exclude="$root/.git/info/exclude"
if [ -f "$exclude" ] && ! grep -qxF '/.team/' "$exclude"; then
    echo '/.team/' >> "$exclude"
fi

protocol="$(cd "$(dirname "$0")" && pwd)/protocolo.md"
roster=""
for role in "${role_list[@]}"; do roster+="${roster:+, }$role=${names[$role]}"; done

created=$(herdr_json workspace create --cwd "$root" --label "$prefix team" --no-focus)
workspace_id=$(jq -r '.result.workspace.workspace_id' <<< "$created")
declare -A panes
first=1
for role in "${role_list[@]}"; do
    if [ "$first" = 1 ]; then
        first=0
        herdr_json tab rename "$(jq -r '.result.tab.tab_id' <<< "$created")" "$role" > /dev/null
        panes[$role]=$(jq -r '.result.root_pane.pane_id' <<< "$created")
    else
        tab=$(herdr_json tab create --workspace "$workspace_id" --cwd "$root" --label "$role" --no-focus)
        panes[$role]=$(jq -r '.result.root_pane.pane_id' <<< "$tab")
    fi
done

for role in "${role_list[@]}"; do
    name=${names[$role]}
    context="Modo herdr: no te lanza una sesion principal; corres en tu propia tab y hablas con los demas con herdr agent prompt. Antes de nada lee $protocol. Equipo herdr: $roster. Tu nombre en herdr: $name. Tablero: .team/"
    # A fresh pane may still be loading its shell; agent start needs the prompt.
    status=""
    for try in 1 2 3 4 5; do
        if herdr agent start "$name" --kind claude --pane "${panes[$role]}" --timeout 60000 -- \
            --agent "team:$role" --name "$name" --append-system-prompt "$context" > /dev/null 2>&1; then
            break
        fi
        # Started but waiting on a dialog (e.g. folder trust): retrying would type into it.
        if status=$(herdr agent get "$name" 2>/dev/null | jq -r '.result.agent.agent_status'); then
            break
        fi
        [ "$try" -eq 5 ] && die "No se pudo arrancar $name en ${panes[$role]}."
        sleep 2
    done
    if [ "$status" = blocked ]; then
        echo "  $role -> $name (${panes[$role]}) ESPERA RESPUESTA: contesta el dialogo en la tab '$role'"
    else
        echo "  $role -> $name (${panes[$role]})"
    fi
done

herdr_json workspace focus "$workspace_id" > /dev/null
echo "Equipo '$prefix' listo en $workspace_id. Habla con el analista en la primera tab."
