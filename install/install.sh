#!/usr/bin/env bash
# Instala ia-dev-kit en macOS o Linux. Sin preguntas: todo va por opciones.
#   ./install/install.sh
#   ./install/install.sh --plugins guardrails,client-policy,team --with-ckb
# El plugin secrets y el MCP de OpenProject son solo para Windows.
set -euo pipefail

plugins="guardrails,client-policy,ckb,team"
source_repo="__OWNER__/ia-dev-kit"
skip_permissions=0
with_ckb=0
while [ $# -gt 0 ]; do
  case "$1" in
    --plugins) plugins="$2"; shift 2 ;;
    --source) source_repo="$2"; shift 2 ;;
    --skip-permissions) skip_permissions=1; shift ;;
    --with-ckb) with_ckb=1; shift ;;
    *) echo "uso: install.sh [--plugins a,b] [--source owner/repo] [--skip-permissions] [--with-ckb]" >&2; exit 2 ;;
  esac
done
repo="$(cd "$(dirname "$0")/.." && pwd)"
step() { printf '\n==> %s\n' "$1"; }

command -v claude >/dev/null || { echo "No se encontró claude. Instala Claude Code: https://code.claude.com" >&2; exit 1; }

step "Marketplace ia-dev-kit ($source_repo)"
if claude plugin marketplace list 2>/dev/null | grep -q ia-dev-kit; then
  claude plugin marketplace update ia-dev-kit
else
  claude plugin marketplace add "$source_repo"
fi

step "Plugins: $plugins"
IFS=, read -ra list <<< "$plugins"
for p in "${list[@]}"; do
  [ "$p" = secrets ] && { echo "secrets es solo para Windows; se omite."; continue; }
  claude plugin install "$p@ia-dev-kit" --scope user || echo "No se pudo instalar $p." >&2
done

if [ "$skip_permissions" = 0 ]; then
  step "Permisos base en ~/.claude/settings.json"
  if command -v python3 >/dev/null; then
    python3 - "$repo/policy/user-settings.json" "$HOME/.claude/settings.json" <<'PY'
import json, os, shutil, sys, time
policy_path, settings_path = sys.argv[1], sys.argv[2]
policy = json.load(open(policy_path, encoding="utf-8"))
settings = {}
if os.path.exists(settings_path):
    shutil.copy(settings_path, f"{settings_path}.bak-ia-dev-kit-{time.strftime('%Y%m%d-%H%M%S')}")
    settings = json.load(open(settings_path, encoding="utf-8"))
else:
    os.makedirs(os.path.dirname(settings_path), exist_ok=True)
perms = settings.setdefault("permissions", {})
added = 0
for kind in ("allow", "ask", "deny"):
    rules = perms.setdefault(kind, [])
    for rule in policy["permissions"].get(kind, []):
        if rule not in rules:
            rules.append(rule); added += 1
json.dump(settings, open(settings_path, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
print(f"Reglas nuevas: {added} (las existentes no se tocan).")
PY
  else
    echo "Falta python3: copia a mano las reglas de policy/user-settings.json a ~/.claude/settings.json." >&2
  fi
fi

if [ "$with_ckb" = 1 ] && ! command -v ckb >/dev/null; then
  step "ckb"
  echo "Instala ckb siguiendo su README (en Linux y macOS: cargo install desde el código fuente)."
fi

printf '\nListo. Abre una sesión nueva de Claude Code. Para revisar: /plugin y /permissions.\n'
