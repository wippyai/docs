---
title: "Sesiones"
description: "Detalles de herramientas, razonamiento, comprobación del lector y compatibilidad en Release 1 y Release 2."
---

# Sesiones

## Detalles de llamadas a herramientas

Release 1 incluye detalles de llamadas en Session 0.8.0 con Web Host 1.0.74. Con la aprobación activa, use Agent 0.5.17. Release 2 añade razonamiento del proveedor y comprobación del lector en Session 0.9.0, Web Host 1.0.75 (paquetes npm 0.0.75, incluido `@wippy-fe/thinking`), `wippy/llm` 0.5.31 y `wippy/agent` 0.5.18.

Configure los requisitos en la dependencia `wippy/session`. El Host lee los ajustes de `GET /api/v1/sessions/capabilities`. No hay un ajuste separado en la facade.

| Requisito | Variable de entorno | Predeterminado | Valores |
|---|---|---|---|
| `session_show_tool_details` | Ninguna | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | Ninguna | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | Ninguna | `live` | `live`, `after_step` |
| `details_viewer_check` | Ninguna | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

En `session_show_tool_details`, el booleano `true` y la cadena `"true"` se leen como `full`. `false` y `"false"` se leen como `none`. Un valor ausente usa `none` sin aviso. Los valores vacíos o no válidos usan `none` y registran un aviso al leerse. Se distinguen mayúsculas y minúsculas y no se eliminan espacios. En `tool_approval_enforcement`, cualquier valor distinto de `off` se lee como `enforce`.

Los ajustes de visibilidad, flujo de razonamiento y comprobación del lector son parámetros del registro. No tienen variables de entorno. Defínalos en `parameters:` de la dependencia Session o con `-o wippy.session:<name>:default=<value>`.

`session_show_thinking` usa las mismas reglas de lectura que `session_show_tool_details`. Con `none`, los clientes no reciben contenido de razonamiento. Con `summary`, reciben una etiqueta y duración. Con `full`, pueden recibir texto legible del proveedor. Los límites del agente y de la sesión pueden reducir el nivel.

Si falta `session_thinking_stream`, se usa `live`. Los valores vacíos o no válidos, incluidos los booleanos, usan `after_step` y registran un WARN al leerse. `after_step` solo envía marcadores durante el paso y entrega texto enmascarado mediante el historial.

Si falta `details_viewer_check`, se usa `false`. El booleano `true` o la cadena `"true"` lo activa. `false` o `"false"` lo desactiva. Cualquier otro valor establecido, incluida una cadena vacía, lo activa y registra un WARN al leerse. Un null de YAML equivale a ausencia; la cadena CLI `"null"` no es válida. Todas las cadenas distinguen mayúsculas y minúsculas y no se recortan.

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

### Razonamiento del proveedor

Los clientes muestran un cuadro de razonamiento por paso del modelo, en orden con las filas de herramientas. Los fragmentos contienen `type: "thinking"`, `session_id`, `response_id` y `details_revision`. `response_id` identifica el paso, no el mensaje del usuario ni la llamada. Use el `response_id` de nivel superior de la fila del historial para asociarla con su cuadro en directo.

Session crea los marcadores `state: "started"` y `state: "finished"`. Los deltas de texto usan `content` y pueden incluir `kind`. El final contiene `duration_ms` y `outcome` (`completed`, `stopped` o `error`). Los marcadores no contienen texto. Varios bloques del proveedor usan un solo par de marcadores. Un paso sin indicios de razonamiento no tiene marcadores. El ajuste de aplicación `none` suprime todos los fragmentos de razonamiento.

Las filas REST del asistente exponen `details.thinking` con los campos del descriptor de herramientas. Solo `full` y `available` añaden el texto completo enmascarado en `details.thinking.text`. `summary` solo entrega etiqueta y duración. `none` no entrega contenido. La omisión conocida del proveedor usa `provider_withheld`; la falta de captura usa `not_captured`. El razonamiento tiene `masked_paths: []` y no usa `pending` en el historial. `data` del asistente sigue siendo la respuesta. REST nunca expone `metadata.thinking` interno ni bloques de reproducción del proveedor.

`metadata.reasoning` solo contiene `duration_ms` y `kind`. Los tipos son `summary`, `text`, `progress`, `withheld` y `none`. Una duración no medida es null. La duración mide el intervalo observado, no CPU del proveedor ni tiempo facturado. Los datos de razonamiento sin contenido pueden permanecer en cualquier nivel.

Las capacidades conservan `call_details: 1` y añaden `session_show_thinking`, el `session_thinking_stream` configurado, `thinking_stream` y `details_viewer_check`. `thinking_stream` solo es true con razonamiento de aplicación `full`, modo `live` y comprobación desactivada. El texto en directo también necesita nivel efectivo `full` en el paso. La falta de capacidad de razonamiento significa desactivado. La lectura de sesión expone el máximo en `session.details.thinking`; cada descriptor puede ser inferior. Historial, filas, lecturas de sesión y fragmentos llevan `details_revision`. Una revisión nueva invalida contenido cargado o en espera.

Con `after_step`, Session une los fragmentos antes de enmascararlos. Las copias exactas de cadenas sensibles de argumentos o resultados de herramientas de toda la sesión pasan a ser `[hidden: sensitive]`, incluidos turnos anteriores y herramientas privadas. Se aplican marcas guardadas y actuales, incluido `writeOnly` del esquema de entrada. Los objetos y arrays marcados aportan sus cadenas descendientes. Solo se enmascaran cadenas con al menos cuatro puntos de código Unicode. La coincidencia distingue mayúsculas y minúsculas y no normaliza. Las coincidencias superpuestas o contiguas forman un solo tramo oculto. Más de 10 000 coincidencias ocultan todo el texto.

REST enmascara la captura completa en ambos modos. El texto en directo con `live` no se enmascara. Un valor dividido entre fragmentos de transporte se enmascara tras unirlos. Un valor que el modelo reescribe, divide en el texto generado o parafrasea no se enmascara. No hay un detector automático de secretos.

Un paso con solo razonamiento y sin respuesta, llamadas, ronda de comportamiento ni presentación final de artefacto no crea fila de asistente, marca de visibilidad ni registro de razonamiento. Puede haberse mostrado texto en directo, pero no vuelve tras recargar. `after_step` entrega marcadores sin texto final para ese paso.

### Comprobación del lector :id=viewer-check

Con `details_viewer_check` activo, Session comprueba cada parte de cada fila REST proyectada con el actor y alcance del lector autenticado:

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part` es `arguments`, `result`, `error` o `timing` en una fila de llamada, y `thinking` en una fila de asistente. `agent_id` es el agente de la fila. `tool_id` es el ID de registro de la herramienta; el razonamiento no tiene uno. Los ID ausentes se omiten, por lo que las políticas ven campos ausentes (`nexists`). `viewer_is_owner` compara el ID del actor lector con el ID del usuario de la sesión.

Una denegación, un error devuelto o lanzado, o la falta de actor reduce esa parte a `none`. Una autorización nunca eleva límites guardados o actuales. Las decisiones solo se guardan en caché dentro de la misma solicitud y sesión para los mismos argumentos. La comprobación no concede acceso a la sesión ni amplía el acceso del propietario. También cubre `latest_message` proyectado y otras rutas REST con detalles.

Los eventos en directo solo llevan descriptores, incluso con `full` y `available`. `summary` y `preview` son null, `has_full` es false y `masked_paths` está vacío. Se omiten el texto de razonamiento y errores; la duración es null. La vista previa enmascarada de una aprobación pendiente conserva su excepción de consentimiento. El razonamiento usa entrega efectiva `after_step` con marcadores sin contenido y duración final null. Las capacidades anuncian `thinking_stream: false` y conservan el modo configurado. Abrir una fila de herramienta o cuadro de razonamiento carga historial REST comprobado.

Cada lectura de historial escribe un registro INFO estructurado con logger `session.details.audit` y mensaje `history read`. Contiene exactamente `reader_id`, `session_id`, `details_revision`, `rows` y `at` (UTC RFC 3339). `rows` cuenta las filas devueltas tras filtrar las privadas, incluido cero. No contiene contenido ni nombres de partes y no indica qué cuadro abrió el lector. En Session 0.9.0, un fallo del registro no hace fallar la lectura. Desde Session 0.9.1, si no se puede escribir el registro, la lectura falla con HTTP 500 y no devuelve historial. Con la comprobación desactivada no hay registro. Una última fila proyectada por sí sola no es una auditoría de lectura del historial.

### Actualización y reversión

Para Release 2, use Session 0.9.0, Web Host 1.0.75 (paquetes npm 0.0.75), `wippy/llm` 0.5.31 y `wippy/agent` 0.5.18. Despliegue el Host que carga detalles comprobados antes de activar `details_viewer_check`. Web Host 1.0.74 y anteriores muestran el contenido permitido en directo como no disponible hasta una lectura del historial con la comprobación activa. Un Host con Session anterior mantiene desactivado el razonamiento si falta `session_show_thinking`.

Para actualizar a Release 2, fije `wippy/llm` 0.5.31, `wippy/agent` 0.5.18 y Session 0.9.0, y cambie la aplicación a la versión de la facade que sirve Web Host 1.0.75. Session y Host pueden cambiar en cualquier orden. Web Host 1.0.75 con Session 0.8.x no muestra razonamiento del proveedor. Web Host 1.0.74 con Session 0.9.0 ignora los fragmentos y campos de razonamiento. Active `session_show_thinking` y `details_viewer_check` al final, cuando Web Host 1.0.75 ya sirva la aplicación.

Session 0.9.0 ya no lee `SESSION_SHOW_TOOL_DETAILS`. Una aplicación que haya definido esta variable de entorno debe configurar el parámetro del paquete `session_show_tool_details` en su lugar. Session 0.8.x también lee el parámetro, por lo que la aplicación puede cambiar antes de actualizarse.

Para revertir Release 2, desactive primero los ajustes con `session_show_thinking: none` y `details_viewer_check: false`. Después vuelva a la versión de la facade que sirve Web Host 1.0.74 y cambie las dependencias `@wippy-fe/*` a `^0.0.74` con una recompilación limpia del frontend. Luego fije Session 0.8.2, `wippy/agent` 0.5.17 y `wippy/llm` 0.5.30 con sus hashes de bloqueo.

La siguiente secuencia de despliegue y reversión corresponde a Release 1.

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
