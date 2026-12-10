---
title: "Sesiones"
description: "Detalles de herramientas, aprobación y compatibilidad en Release 1."
---

# Sesiones

## Detalles de llamadas a herramientas

Release 1 incluye detalles de llamadas en Session 0.8.0 con Web Host 1.0.74. Con la aprobación activa, use Agent 0.5.17. La visualización del razonamiento, `thinking_display` y la comprobación del lector pertenecen a Release 2 y no están disponibles en Release 1.

Configure los requisitos en la dependencia `wippy/session`. El Host lee los ajustes de `GET /api/v1/sessions/capabilities`. No hay un ajuste separado en la facade.

| Requisito | Variable de entorno | Predeterminado | Valores |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

En `session_show_tool_details`, el booleano `true` y la cadena `"true"` se leen como `full`. `false` y `"false"` se leen como `none`. Un valor ausente usa `none` sin aviso. Los valores vacíos o no válidos usan `none` y registran un aviso al leerse. Se distinguen mayúsculas y minúsculas y no se eliminan espacios. En `tool_approval_enforcement`, cualquier valor distinto de `off` se lee como `enforce`.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

El ajuste de la aplicación limita `arguments`, `result`, `error` y `timing`. El trait `wippy.session.traits:call_details`, `meta.display` de la herramienta y `config.call_details` de la sesión pueden reducir cada nivel. Se aplica el nivel más bajo. Las lecturas aplican los límites guardados y actuales y combinan ambas listas de máscaras. Subir un límite o quitar una marca sensible no revela contenido anterior. Una fila sin una marca de visibilidad válida no expone detalles.

| Nivel | Contenido visible |
|---|---|
| `none` | No hay detalles. El estado de las llamadas públicas sigue visible. |
| `summary` | Una línea creada a partir de argumentos o resultados enmascarados. Los errores muestran `The tool failed`. Puede mostrar la duración de ejecución. |
| `full` | Valores completos enmascarados y una vista previa limitada. Puede mostrar la duración de ejecución. |

La duración de ejecución no incluye el tiempo de espera de aprobación.

Una tarjeta de aprobación nativa pendiente siempre muestra una vista previa enmascarada de los argumentos, incluso en `none`. Tras la decisión se aplican los límites normales. El almacenamiento y el contexto del modelo conservan los valores originales completos. Los límites de visualización solo afectan a los datos que reciben usuarios y clientes. El modelo puede repetir un valor oculto en su respuesta. Consulte [los ajustes para autores de herramientas](./agents.md#tool-detail-display).

### Clientes del historial REST

Compruebe `call_details: 1` en las capacidades. Las filas de función y delegación tienen `details.arguments`, `details.result`, `details.error` y `details.timing`. Cada descriptor tiene la siguiente forma:

```ts
type ToolDetail = {
  level: "none" | "summary" | "full"
  availability: "available" | "restricted" | "not_captured" | "pending"
  summary: string | null
  preview: { value: unknown, cut: string[], numbers: string[] } | null
  has_full: boolean
  masked_paths: string[]
}
```

`availability` es `available`, `restricted`, `not_captured` o `pending`. En `none`, `summary` y `preview` son null, `has_full` es false y `masked_paths` está vacío. Un null JSON capturado puede ser `available` y se distingue de un valor ausente. `preview.value` se limita a 8192 bytes UTF-8 y a una profundidad de contenedores de 6. `cut` enumera las rutas acortadas. `numbers` enumera los números representados como cadenas exactas.

Actualice los clientes que leen valores sin filtrar de `data` o `metadata.result`, incluidas las vistas administrativas del historial. Use `details` para decidir qué mostrar. Los campos se mantienen por compatibilidad, pero ya no devuelven valores sin restricciones. En `full`, `data` contiene los argumentos como texto JSON enmascarado y `metadata.result` contiene el resultado o fallo JSON nativo enmascarado. Por debajo del nivel correspondiente son null. Los valores completos no se recortan al tamaño de la vista previa. El `data` de la respuesta del asistente no cambia.

Las respuestas del historial y las filas proyectadas incluyen `details_revision`. `latest_message` usa el mismo filtro. Las llamadas privadas no tienen filas ni eventos para clientes. En llamadas no ejecutadas por un motivo de aprobación, el cliente redacta la nota a partir del estado de aprobación. No recibe la instrucción guardada para el modelo como texto de error.

### Actualización y reversión

Despliegue primero Web Host 1.0.74, después Session 0.8.0 y por último Agent 0.5.17. Las aplicaciones que muestran valores guardados fuera del chat deben establecer `session_show_tool_details: full` para conservar los valores permitidos. Las herramientas privadas y los campos sensibles siguen ocultos.

Para revertir, fije primero Agent en 0.5.16 y después Session en 0.7.4. Luego vuelva a compilar los consumidores. Session 0.7.4 ignora las marcas de detalles guardadas. La reversión elimina las correcciones de filtraciones, las reglas de herramientas privadas y el rechazo de `all_strict`. También elimina las garantías de visualización de Release 1 y reduce la seguridad.

## Ajustes de aprobación de herramientas

La aprobación nativa solo está activa con `enforce` y el trait de aprobación en el agente activo. `off` omite el control y registra las comprobaciones omitidas. Mantiene la validación del trait, la activación guardada y el aislamiento de artefactos. Las opciones no válidas del trait, incluidas las claves desconocidas, terminan el turno con `tool_approval_config_invalid` antes de llamar al modelo.

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| Opción | Predeterminado | Valores |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 a 3600 |
| `max_requests_per_turn` | 10 | 1 a 50 |
