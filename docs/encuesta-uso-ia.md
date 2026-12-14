# Encuesta de uso de IA: un prompt en lugar de un formulario

Cada persona pega el prompt de abajo en el agente que más usa (Claude Code, Codex, Kiro u otro).
El agente revisa **localmente** las sesiones de los últimos 90 días y llena un reporte con formato
fijo. La persona no tiene que recordar qué metodología usa: el agente lo deduce de lo que hizo.

- Nada sale de la máquina sin que la persona lo vea: el agente guarda el reporte en un archivo y la
  persona decide si lo envía.
- El reporte lleva solo conteos, categorías y evidencias genéricas: nada de código, contenido de
  archivos, nombres de clientes o proyectos, ni secretos.
- Sirve para un diagnóstico de adopción, no para evaluar a nadie: si alguien está por debajo del
  nivel de su rol, la respuesta es acompañamiento.

Para consolidar los reportes de todo el equipo: [`tools/encuesta/consolidar.ps1`](../tools/encuesta/consolidar.ps1).

## El prompt

````text
Quiero un diagnóstico de cómo uso la IA, sacado de mis sesiones pasadas y no de lo que yo recuerde.
Trabaja solo en local y en modo de lectura: no modifiques nada salvo el archivo del reporte.

PRIVACIDAD (obligatorio)
- No copies al reporte código, contenido de archivos, prompts textuales, nombres de clientes,
  de proyectos o de repos, URLs internas, correos ni secretos. Solo conteos, categorías y
  evidencias genéricas ("usa plan.md antes de implementar", no "plan del módulo X de ACME").
- Si al leer encuentras credenciales, no las repitas ni las menciones.
- No envíes nada a internet.

ALCANCE (para que sea rápido)
- Conteos generales (sesiones, días activos, último uso por herramienta): últimos 90 días, usando
  solo fechas y nombres de archivo, sin abrirlos.
- Todo lo demás (pasos 2 a 5): solo las 100 SESIONES MÁS RECIENTES, sumando todas las
  herramientas. Si usó más de una en los 90 días, reparte: hasta 20 de cada herramienta
  secundaria y el resto de la principal, para que todas tengan muestra. Fuera de esas 100 solo
  puedes abrir una sesión por herramienta para entender su formato, sin usar sus datos.
- Cuando leas texto de mensajes (para clasificar o detectar correcciones), toma como mucho los
  primeros 300 caracteres y reemplaza antes de leerlos URLs, correos, rutas de usuario y cosas que
  parezcan claves o tokens por [x].

1. FUENTES. Revisa cuáles de estas existen y usa todas las que encuentres:
   - Claude Code: ~/.claude/projects/*/*.jsonl (una sesión por archivo), ~/.claude/history.jsonl,
     ~/.claude/settings.json, ~/.claude/agents, ~/.claude/skills, ~/.claude/plugins/installed_plugins.json
     y los "mcpServers" de ~/.claude.json (léelos del archivo; no ejecutes `claude mcp list`,
     que se conecta a los servidores).
   - Codex: ~/.codex/sessions/AAAA/MM/DD/*.jsonl o *.jsonl.zst (si están comprimidas y no puedes
     abrirlas, usa solo nombres y fechas de archivo), ~/.codex/history.jsonl, ~/.codex/config.toml.
   - Kiro: ~/.kiro/sessions/*/sess_*/messages.jsonl, ~/.kiro/steering, ~/.kiro/skills, ~/.kiro/agents,
     y en Windows %APPDATA%/Kiro/User/globalStorage/kiro.kiroagent.
   - Otros (Copilot, Cursor, Gemini CLI, etc.): búscalos en su carpeta de configuración si existen.
   - En los repos que aparezcan en las sesiones: si existen CLAUDE.md, AGENTS.md, .kiro/specs,
     .kiro/steering, .kiro/hooks, .claude/ o .team/ (solo cuenta cuántos, no los leas a fondo).
   Son archivos grandes: no los leas completos. Escribe un script temporal (Python, Node o
   PowerShell, lo que haya) que calcule las métricas y lee solo su salida. Bórralo al terminar.

2. MÉTRICAS por herramienta: sesiones, días activos, fecha del último uso, mensajes escritos por
   la persona, proyectos distintos (solo el número), modelos usados, modo de permisos habitual
   (supervisado, auto-aceptar, sin permisos), herramientas más usadas por el agente (editar,
   terminal, búsqueda, web, MCP, subagentes), veces que la persona rechazó o interrumpió una acción,
   y avisos de límite de uso alcanzado.

2b. MODELOS. Para cada modelo usado, saca qué parte del trabajo hace y si se queda corto:
   - Dónde está el modelo: Claude Code lo guarda en cada respuesta ("message.model" en los .jsonl;
     el esfuerzo de razonamiento en settings y en los cambios con /model o /effort). Codex, en
     config.toml ("model") y en el contexto de cada turno de las sesiones. Kiro, en "modelId" de
     session.json de cada sesión; si es "auto", lo eligió el router y no se sabe cuál: repórtalo como
     "kiro-auto". En Kiro también lee "agentMode" (vibe o spec) y "autopilot".
   - Por modelo: porcentaje de respuestas, sesiones en las que se usó, y estas señales de que se
     quedó corto, normalizadas por sesión:
     · escalado: en la misma sesión la persona cambió a un modelo más capaz o subió el esfuerzo;
     · correcciones: mensajes de la persona que corrigen al agente ("no", "eso no", "sigue fallando",
       "otra vez", "revierte", "no funciona");
     · ciclos: el mismo comando o prueba falló 3 o más veces seguidas;
     · abandono: la sesión terminó con una interrupción o un error sin resolver.
   - Compara los modelos entre sí en tareas parecidas (por categoría de uso). Si uno tiene claramente
     más señales, dilo; si hay pocos datos para concluir, dilo también en lugar de forzar una conclusión.

3. USOS. Toma el primer mensaje de la persona en cada una de las 100 sesiones y clasifícalos
   en: implementar, depurar, revisar-codigo, pruebas, documentar, requisitos-analisis, arquitectura,
   infraestructura-devops, datos-sql, investigar-aprender, gestion-tareas, otro. Da el porcentaje.

4. METODOLOGÍA. Deduce cómo trabaja con evidencia de las sesiones:
   - instruccion-directa: pide el cambio y el agente lo hace.
   - plan-primero: pide o aprueba un plan antes de implementar (modo plan, plan.md).
   - spec-driven: requisitos, diseño y tareas antes del código (.kiro/specs, BRD, historias).
   - multiagente: subagentes o equipos de agentes en paralelo.
   - Indica si usa revisión independiente (subagente revisor, /code-review) y si escribe pruebas.

5. NIVEL DE ADOPCIÓN (0 a 6), el más alto con evidencia de uso real y repetido, no de una prueba:
   0 sin IA · 1 conversacional (chat) · 2 copilotos (asistente de código en el editor o terminal) ·
   3 IA personalizada (instrucciones de proyecto, skills, agentes propios, RAG, bases de conocimiento) ·
   4 automatización (hooks, flujos programados, IA en pipelines) · 5 agentes (tareas completas con
   herramientas y aprobación humana, MCP) · 6 multiagente (varios agentes coordinados).

6. REPORTE. Guarda en ~/uso-ia-reporte.json exactamente este formato (null si no hay dato):
{
  "version": 1,
  "fecha": "AAAA-MM-DD",
  "periodo_dias": 90,
  "sesiones_analizadas": 100,
  "rol": null,
  "plan": null,
  "deseo_ia": null,
  "herramientas": [
    { "nombre": "claude-code", "sesiones": 0, "dias_activos": 0, "ultimo_uso": "AAAA-MM-DD",
      "mensajes_persona": 0, "proyectos": 0, "modelos": [], "modo_permisos": "supervisado" }
  ],
  "modelos": [
    { "modelo": "claude-opus-5-5", "herramienta": "claude-code", "porcentaje_respuestas": 0,
      "sesiones": 0, "usos_principales": [], "escalados": 0, "correcciones_por_sesion": 0,
      "correcciones_por_100_mensajes": 0,
      "ciclos_de_error": 0, "sesiones_abandonadas": 0 }
  ],
  "modelo_corto": { "hay_evidencia": false, "modelo": null, "en_que_tareas": [], "explicacion": "" },
  "usos_porcentaje": { "implementar": 0, "depurar": 0, "revisar-codigo": 0, "pruebas": 0,
    "documentar": 0, "requisitos-analisis": 0, "arquitectura": 0, "infraestructura-devops": 0,
    "datos-sql": 0, "investigar-aprender": 0, "gestion-tareas": 0, "otro": 0 },
  "metodologia": { "principal": "instruccion-directa", "tambien": [], "revision_independiente": false,
    "escribe_pruebas": false, "evidencia": [] },
  "personalizacion": { "instrucciones_proyecto": 0, "skills": 0, "agentes": 0, "hooks": 0,
    "plugins": 0, "mcp": [] },
  "autonomia": { "modo_habitual": "supervisado", "rechazos_o_interrupciones": 0 },
  "nivel_adopcion": { "nivel": 0, "nombre": "", "evidencia": "" },
  "fricciones": [],
  "resumen": ""
}
   - "mcp": solo nombres de servidores genéricos (github, openproject, ckb); si un nombre revela un
     cliente, pon "privado".
   - "correcciones_por_100_mensajes": correcciones de la persona por cada 100 mensajes suyos con ese
     modelo. Es la medida para comparar: por sesión engaña, porque las sesiones largas acumulan más.
   - "modelo_corto": true solo si un modelo tiene claramente más escalados, correcciones o ciclos
     que los demás en el mismo tipo de tarea. Di en qué tareas y por qué, en una o dos frases.
   - "fricciones": una por elemento, con el formato "Categoría corta: detalle" (ej. "Límite de uso:
     se alcanzó 4 veces"), para poder agruparlas entre personas. Problemas que se repiten (límites de uso, errores de herramienta, sesiones que
     se abandonan, mucho retrabajo), con su frecuencia aproximada.
   - "resumen": 3 a 5 frases en español sobre cómo usa la IA y qué le ayudaría a subir de nivel.

7. Al final pregúntame solo esto y actualiza el archivo con mis respuestas:
   a) ¿Cuál es tu rol? (desarrollo, qa, analisis-negocio, pm, ux, arquitectura, devops, datos,
      seguridad, preventa, administracion, direccion, otro)
   b) ¿Qué plan o cuenta usas en cada herramienta? (ej. "claude-pro-20", "claude-max-100",
      "claude-max-200", "kiro-pro", "kiro-power", "empresa", "no-se")
   c) En una línea: ¿qué te gustaría hacer con IA que hoy no puedes?
   Guarda a) en "rol", b) en "plan" y c) en "deseo_ia". Luego muéstrame el JSON completo y dime la ruta del archivo. No lo envíes a ningún lado.
````

## Notas

- Analiza a fondo solo las 100 sesiones más recientes: alcanza para ver patrones y mantiene el tiempo
  acotado (unos 10 minutos con Sonnet en una máquina con ~300 sesiones de cuatro herramientas). Los conteos de 90 días salen de las fechas de archivo. Conviene un modelo capaz (Sonnet u Opus).
- Si la persona usa varias herramientas, basta con correrlo en una: el prompt revisa las carpetas de todas.
- En Kiro con el modelo en `auto` el router elige y no queda registro de cuál respondió: esas sesiones
  cuentan como `kiro-auto` y no sirven para comparar modelos. Para comparar, hay que fijar el modelo.
- Las señales de "modelo corto" son indirectas: más correcciones también pueden venir de tareas más
  difíciles. Por eso el prompt compara modelos en el mismo tipo de tarea y pide no forzar conclusiones.
- Codex guarda sus sesiones comprimidas con zstd; si no hay forma de abrirlas, el reporte de Codex
  queda con fechas y conteos de archivos, sin usos.
