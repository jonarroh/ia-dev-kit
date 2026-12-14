---
name: team
description: Ejecuta una tarea con el equipo de agentes (analista, backend, frontend, revisor, qa) y un punto de aprobación humana antes de implementar. Úsala cuando la persona escriba /team o pida trabajar "con el equipo". Argumentos opcionales "ligero", "completo" o "herdr" seguidos de la tarea.
---

# /team — equipo de agentes con aprobación humana

Tú coordinas. Los roles son subagentes de este plugin: `team:analista`, `team:backend`,
`team:frontend`, `team:revisor` y `team:qa`. Se comunican por archivos en `.team/` (en la raíz del
proyecto), no por mensajes largos.

## 1. Elige el modo

Toma el modo del primer argumento (`ligero` o `completo`). Si no viene, usa **ligero** y dilo en
una línea: "Modo ligero; si tienes plan Max puedes usar /team completo".

| | Ligero (plan Pro, ~$20) | Completo (plan Max) |
|---|---|---|
| Plan | Lo escribes tú, en esta sesión | Subagente `team:analista` con `model: opus` |
| Implementación | Tú mismo, en esta sesión | `team:backend` y `team:frontend` en paralelo si no dependen uno del otro |
| Revisión | `team:revisor` (sonnet) | `team:revisor` con `model: opus` |
| Pruebas | `team:qa` con `model: haiku`, solo si hay criterios que se puedan probar | `team:qa` (sonnet) |

Por qué: cada subagente arranca con su propio contexto y relee el código. En el plan Pro, cuatro
subagentes por tarea agotan el límite de uso en pocas horas. El modo ligero conserva lo que más
importa, un plan aprobado y una revisión independiente, con el menor número de contextos.

## 2. Plan y aprobación (los dos modos)

1. Entiende el pedido leyendo el código. Si es ambiguo, pregunta antes de planear.
2. Escribe `.team/plan.md` (o pídeselo a `team:analista` en modo completo) con: el objetivo en una o
   dos líneas, las tareas con su dueño y los archivos que tocan, un criterio de "listo" verificable
   por tarea y las dependencias entre backend y frontend.
3. Muéstrale el plan a la persona y **espera su visto bueno**. No implementes nada antes. Es el punto
   de aprobación humana de la política (planear una tarea completa requiere confirmación).

## 3. Implementación

- **Ligero:** implementa tú siguiendo el plan y marca cada tarea como `lista` en `.team/plan.md`.
- **Completo:** lanza `team:backend` y `team:frontend` con su tarea y la ruta del plan. Si frontend
  depende de un contrato de backend, primero backend escribe `.team/contrato-<tema>.md`.

## 4. Revisión y pruebas

1. Lanza `team:revisor`. Escribe sus hallazgos en `.team/review-<tema>.md`.
2. Corrige lo que reporte (ligero: tú; completo: el dueño del área) y vuelve a pedir revisión solo si
   el cambio fue grande.
3. Lanza `team:qa` contra los criterios del plan. Escribe `.team/qa-<tema>.md`.
4. Resúmele a la persona qué quedó, qué falló y qué falta. **Nadie hace commit ni push**: eso lo
   decide la persona.

## Modo herdr (opcional): el flujo completo, una tab por agente

Si el primer argumento es `herdr`, no coordines tú: abre el equipo en herdr,
donde cada rol corre en su propia tab y la persona habla directamente con el analista.

1. Verifica que `HERDR_ENV` sea `1`. Si no, di que este modo solo funciona dentro de una pane de
   herdr y ofrece el modo ligero o completo.
2. Ejecuta `team-herdr` (viene en este plugin) con lo que traigan los argumentos:
   `team-herdr [--roles analista,backend] [--prefix x] [--path ruta]`. Por defecto abre los cinco roles.
3. Si falla porque los nombres ya están en uso, hay un equipo abierto con ese prefijo: ofrece otro
   `--prefix`. Ante otro error, muestra el mensaje tal cual.
4. Si sale bien, lista los agentes que arrancaron y recuerda que se empieza hablando con el analista
   en la primera tab. Es el modo más caro: cinco sesiones completas a la vez.

## Reglas de consumo (todos los roles)

El costo de un equipo de agentes es turnos × tamaño de contexto, no lo que se escribe.

- Pásale a cada subagente solo lo que necesita: su tarea y la ruta del plan, no el historial.
- Lo largo (planes, contratos, hallazgos) va en `.team/`; en el mensaje solo la ruta.
- Salidas de herramientas acotadas: pruebas en modo silencioso mostrando solo fallas, diffs con
  `--stat` primero, logs a un archivo y leídos con `tail` o `grep`.
- No relean archivos completos que ya leyeron.
- Si un subagente lleva dos intentos sin avanzar, para y pregúntale a la persona.

Agrega `.team/` al `.gitignore` del proyecto si no está.
