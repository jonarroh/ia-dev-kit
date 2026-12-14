#!/usr/bin/env bash
# Política de IA por cliente.
#   session: al iniciar, le dice al agente qué permite el contrato (o que falta registrarlo).
#   prompt:  si el contrato no permite IA, bloquea cada mensaje (salida 2).
# Busca .ai-policy.yml en la raíz del proyecto. Formato en docs/ai-policy.md.

mode="${1:-session}"
cat >/dev/null  # el evento llega por stdin; aquí no hace falta

root="${CLAUDE_PROJECT_DIR:-$PWD}"
file="$root/.ai-policy.yml"

value() {  # valor de una clave de primer nivel, sin comillas ni comentarios
  sed -n "s/^$1:[[:space:]]*//p" "$file" | head -1 | sed 's/[[:space:]]*#.*$//; s/^["'\'']//; s/["'\'']$//' | tr -d '\r'
}

if [ ! -f "$file" ]; then
  if [ "$mode" = "session" ]; then
    echo "Este repositorio no tiene .ai-policy.yml. Si es un proyecto con cliente, antes de trabajar con código o datos del cliente pídele a la persona que registre la política de IA del contrato (ver la plantilla en el plugin client-policy). Si es un proyecto interno, ignora este aviso."
  fi
  exit 0
fi

ia="$(value ia)"
cliente="$(value cliente)"

case "$ia" in
  no-permitida)
    msg="El contrato con ${cliente:-este cliente} no permite usar IA en este proyecto (.ai-policy.yml). No proceses su código ni sus datos con el agente."
    if [ "$mode" = "prompt" ]; then echo "$msg" >&2; exit 2; fi
    echo "$msg"
    ;;
  condicionada)
    [ "$mode" = "session" ] || exit 0
    echo "Política de IA de ${cliente:-este cliente} (.ai-policy.yml): permitida con condiciones. Cúmplelas en todo el trabajo de esta sesión:"
    sed -n '/^condiciones:/,/^[^[:space:]-]/p' "$file" | grep -E '^[[:space:]]*-' | tr -d '\r'
    ;;
  permitida)
    [ "$mode" = "session" ] && echo "Política de IA de ${cliente:-este cliente} (.ai-policy.yml): permitida. Aplican las reglas generales: el código y los datos del cliente son confidenciales y no se mezclan con los de otros clientes."
    ;;
  *)
    [ "$mode" = "session" ] && echo ".ai-policy.yml tiene un valor de 'ia' no reconocido ('$ia'). Valores válidos: permitida, condicionada, no-permitida. Pídele a la persona que lo corrija."
    ;;
esac
exit 0
