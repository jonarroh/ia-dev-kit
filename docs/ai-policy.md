# `.ai-policy.yml`: la política de IA de cada cliente

En consultoría el código y los datos son del cliente, y algunos contratos limitan o prohíben la IA.
Antes de empezar un proyecto, el gerente del proyecto registra con Legal qué permite el contrato, en un
archivo en la raíz del repositorio. Si el contrato es más estricto que la política interna, manda el contrato.

## Formato

```yaml
cliente: Nombre del cliente
ia: condicionada            # permitida | condicionada | no-permitida
contrato: Anexo B, cláusula 12
revisado: 2026-12-14
responsable: Nombre del gerente
condiciones:                # solo si ia es condicionada; una por línea, en lenguaje claro
  - Solo Claude Code sobre Bedrock.
  - Sin datos personales ni de producción; solo código y datos de prueba.
```

Plantilla: [`plugins/client-policy/templates/ai-policy.yml`](../plugins/client-policy/templates/ai-policy.yml).

## Qué hace el plugin `client-policy`

| Valor de `ia` | Al iniciar la sesión | En cada mensaje |
|---|---|---|
| `permitida` | Recuerda que el código del cliente es confidencial y no se mezcla con otros | Nada |
| `condicionada` | Le pasa las condiciones al agente | Nada |
| `no-permitida` | Avisa | **Bloquea el mensaje** |
| sin archivo | Pide registrar la política si es un proyecto con cliente | Nada |

## Recomendaciones

- Versiona el archivo: el historial de git deja constancia de quién lo cambió y cuándo.
- Protégelo con CODEOWNERS para que solo el gerente o Legal lo modifiquen.
- Revísalo cuando cambie el contrato y, como mínimo, cada trimestre.
