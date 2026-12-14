# Protocolo del equipo de agentes en herdr (modo opcional)

Lo leen los agentes del plugin `team` cuando se abren con `team-herdr`: cada rol corre en su propia
tab de herdr y la persona habla directamente con el analista.

## Quién es quién

Los nombres reales (llevan prefijo, ej. `miapp-backend`) vienen en tu system prompt, en la línea
`Equipo herdr:`.

| Rol | Hace | No hace |
|---|---|---|
| analista | Entiende el pedido, escribe el plan, espera el visto bueno de la persona y reparte | Escribir código de producción |
| backend | Servidor, API, datos | Tocar el frontend |
| frontend | UI y cliente | Tocar el servidor |
| revisor | Revisa el diff y reporta hallazgos | Editar código |
| qa | Prueba el comportamiento y escribe tests | Arreglar bugs de producción |

## Cómo hablar con otro agente

```bash
herdr agent prompt <nombre> "[de <tu-nombre>] <mensaje corto>"
```

- **Nunca uses `--wait`**: bloquearías tu turno esperando al otro.
- Un mensaje es una línea de menos de ~300 caracteres. Lo largo (planes, contratos, hallazgos) va en
  un archivo en `.team/` y en el mensaje solo pasas la ruta.
- Si el destinatario está `blocked` (`herdr agent get <nombre>`), no insistas: avísale a la persona.

## Tablero compartido: `.team/`

- `.team/plan.md`: lo escribe el analista. Tareas, dueño y estado (`pendiente | en curso | lista | bloqueada`).
- `.team/contrato-*.md`: contratos entre backend y frontend. Se acuerdan antes de implementar.
- `.team/review-*.md` y `.team/qa-*.md`: hallazgos del revisor y de QA.

Al terminar una tarea, actualiza su estado en `plan.md` y avisa a quien siga.

## Reglas para no pisarse

- Todos trabajan sobre el mismo working tree: **cada uno edita solo los archivos de su área**.
- **Nadie hace commit ni push**: eso lo decide la persona.
- **El analista no reparte nada hasta que la persona apruebe el plan.**
- No respondas acuses de recibo ("ok", "gracias"): escribe solo con un resultado, una pregunta
  concreta o un bloqueo.
- Si llevas dos idas y vueltas con otro agente sin avanzar, para y pregúntale a la persona.

## Consumo

En un equipo de agentes casi todo el costo es releer contexto: turnos × tamaño de contexto.
Este modo abre cinco sesiones completas, así que conviene tener un plan con límite alto (Max).

- Al cerrar un bloque de trabajo, deja el estado en `.team/` y pide que te reinicien con sesión
  limpia. No arrastres días de historial.
- Al arrancar, lee solo tu parte del tablero (el plan y el contrato de tu tarea).
- Escribe solo para entregar, para un bloqueo o para una pregunta que te impide avanzar.
- Salidas acotadas: pruebas mostrando solo fallas, diffs con `--stat` primero, logs a archivo.
- Un solo entorno para probar (una API, un front, una base). Lo extra se baja al terminar.
- Abre solo los roles que la iteración necesita (`team-herdr --roles backend,revisor`).
