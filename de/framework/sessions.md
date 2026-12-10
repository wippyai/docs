---
title: "Sitzungen"
description: "Tool-Details, Thinking, Viewer-Prüfung und Kompatibilität in Release 1 und Release 2."
---

# Sitzungen

## Details zu Tool-Aufrufen

Release 1 liefert Details zu Tool-Aufrufen mit Session 0.8.0 und Web Host 1.0.74. Verwenden Sie bei aktiver Tool-Freigabe Agent 0.5.17. Release 2 ergänzt Provider-Thinking und die Viewer-Prüfung mit Session 0.9.0, Web Host 1.0.75 (npm-Pakete 0.0.75, einschließlich `@wippy-fe/thinking`), `wippy/llm` 0.5.31 und `wippy/agent` 0.5.18.

Setzen Sie die Anforderungen an der Abhängigkeit `wippy/session`. Der Host liest die Einstellungen aus `GET /api/v1/sessions/capabilities`. Eine eigene Facade-Einstellung gibt es nicht.

| Anforderung | Umgebungsvariable | Standard | Werte |
|---|---|---|---|
| `session_show_tool_details` | Keine | `none` | `none`, `summary`, `full` |
| `session_show_thinking` | Keine | `none` | `none`, `summary`, `full` |
| `session_thinking_stream` | Keine | `live` | `live`, `after_step` |
| `details_viewer_check` | Keine | `false` | `true`, `false` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

Bei `session_show_tool_details` gelten der boolesche Wert `true` und die Zeichenfolge `"true"` als `full`. `false` und `"false"` gelten als `none`. Ein fehlender Wert verwendet `none` ohne Warnung. Leere oder ungültige Werte verwenden `none` und erzeugen beim Einlesen eine Warnung. Groß- und Kleinschreibung sind relevant. Leerzeichen werden nicht entfernt. Bei `tool_approval_enforcement` gilt jeder Wert außer `off` als `enforce`.

Die Einstellungen für Sichtbarkeit, Thinking-Stream und Viewer-Prüfung sind Registry-Parameter. Sie haben keine Umgebungsvariablen. Setzen Sie sie unter `parameters:` an der Session-Abhängigkeit oder mit `-o wippy.session:<name>:default=<value>`.

`session_show_thinking` verwendet dieselben Einleseregeln wie `session_show_tool_details`. Bei `none` erhalten Clients keinen Thinking-Inhalt. Bei `summary` erhalten sie eine Bezeichnung und Dauer. Bei `full` können sie lesbaren Provider-Text erhalten. Agenten- und Sitzungsgrenzen können die Stufe senken.

Ein fehlender Wert für `session_thinking_stream` verwendet `live`. Leere oder ungültige Werte, einschließlich boolescher Werte, verwenden `after_step` und erzeugen beim Einlesen eine WARN. `after_step` sendet während des Schritts nur Markierungen und liefert maskierten Text über den Verlauf.

Ein fehlendes `details_viewer_check` verwendet `false`. Der boolesche Wert `true` oder die Zeichenfolge `"true"` aktiviert die Prüfung. `false` oder `"false"` deaktiviert sie. Jeder andere gesetzte Wert, auch eine leere Zeichenfolge, aktiviert sie und erzeugt beim Einlesen eine WARN. YAML-null gilt als fehlend; die CLI-Zeichenfolge `"null"` ist ungültig. Alle Einstellungszeichenfolgen unterscheiden Groß- und Kleinschreibung. Leerzeichen werden nicht entfernt.

```yaml
- name: dep.wippy.session
  kind: ns.dependency
  component: wippy/session
  parameters:
    - name: session_show_tool_details
      value: full
```

Die App-Einstellung begrenzt `arguments`, `result`, `error` und `timing`. Der Agent-Trait `wippy.session.traits:call_details`, `meta.display` des Tools und `config.call_details` der Sitzung können jede Stufe senken. Die niedrigste Stufe gilt. Beim Lesen gelten gespeicherte und aktuelle Grenzen sowie beide Maskenlisten. Höhere Grenzen oder entfernte Sensitivitätsmarkierungen geben ältere Inhalte nicht frei. Zeilen ohne gültige Sichtbarkeitsmarkierung zeigen keine Details.

| Stufe | Sichtbarer Inhalt |
|---|---|
| `none` | Keine Details. Der Status öffentlicher Aufrufe bleibt sichtbar. |
| `summary` | Eine Zeile aus maskierten Argumenten oder Ergebnissen. Fehler zeigen `The tool failed`. Die Ausführungsdauer kann sichtbar sein. |
| `full` | Vollständige maskierte Werte und eine begrenzte Vorschau. Die Ausführungsdauer kann sichtbar sein. |

Die Ausführungsdauer enthält keine Wartezeit auf die Freigabe.

Eine wartende native Freigabekarte zeigt auch bei `none` eine maskierte Argumentvorschau. Nach der Entscheidung gelten die normalen Grenzen. Speicher und Modellkontext behalten die vollständigen Originalwerte. Anzeigegrenzen betreffen nur Daten für Benutzer und Clients. Das Modell kann einen verborgenen Wert in seiner Antwort wiederholen. Siehe [Einstellungen für Tool-Autoren](./agents.md#tool-detail-display).

### REST-Clients für den Verlauf

Prüfen Sie `call_details: 1` in den Capabilities. Funktions- und Delegationszeilen enthalten `details.arguments`, `details.result`, `details.error` und `details.timing`. Jeder Deskriptor hat folgende Form:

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

`availability` ist `available`, `restricted`, `not_captured` oder `pending`. Bei `none` sind `summary` und `preview` null, `has_full` ist false und `masked_paths` ist leer. Ein erfasster JSON-null-Wert kann `available` sein und unterscheidet sich von einem fehlenden Wert. `preview.value` ist auf 8192 UTF-8-Bytes und Containertiefe 6 begrenzt. `cut` nennt gekürzte Pfade. `numbers` nennt Zahlen, die als exakte Zeichenfolgen vorliegen.

Aktualisieren Sie Clients, die rohe Aufrufwerte aus `data` oder `metadata.result` lesen, auch administrative Verlaufsansichten. Verwenden Sie `details` für die Anzeigeentscheidung. Die Felder bleiben zur Kompatibilität erhalten, liefern aber keine uneingeschränkten Rohwerte mehr. Bei `full` enthält `data` maskierten JSON-Text der Argumente und `metadata.result` den maskierten nativen JSON-Ergebnis- oder Fehlerwert. Unter der jeweiligen Stufe sind sie null. Vollständige Werte werden nicht auf die Vorschaugröße gekürzt. `data` der Assistentenantwort bleibt unverändert.

Verlaufsantworten und projizierte Zeilen enthalten `details_revision`. Für `latest_message` gilt derselbe Filter. Private Aufrufe haben weder Clientzeilen noch Events. Bei Aufrufen, die wegen einer Freigabe nicht liefen, formuliert der Client den Hinweis anhand des Freigabestatus. Die gespeicherte Modellanweisung wird nicht als Fehlertext gesendet.

### Provider-Thinking

Clients zeigen ein Thinking-Feld pro Modellschritt in Reihenfolge mit den Tool-Zeilen. Thinking-Chunks enthalten `type: "thinking"`, `session_id`, `response_id` und `details_revision`. `response_id` bezeichnet den Modellschritt, nicht die Benutzernachricht oder den Tool-Aufruf. Ordnen Sie das Live-Feld über die `response_id` auf oberster Ebene der Verlaufszeile zu.

Session erzeugt die Markierungen `state: "started"` und `state: "finished"`. Textdeltas verwenden `content` und können `kind` enthalten. Ein Abschluss enthält `duration_ms` und `outcome` (`completed`, `stopped` oder `error`). Markierungen enthalten keinen Text. Mehrere Provider-Blöcke verwenden ein Markierungspaar. Ohne Thinking-Nachweis gibt es keine Markierungen. Die App-Einstellung `none` unterdrückt alle Thinking-Chunks.

REST-Assistentenzeilen liefern `details.thinking` mit den Feldern des Tool-Deskriptors. Nur `full` und `available` ergänzen den vollständigen maskierten Text in `details.thinking.text`. `summary` liefert nur Bezeichnung und Dauer. `none` liefert keinen Inhalt. Bekanntes Zurückhalten durch den Provider verwendet `provider_withheld`; eine fehlende Erfassung verwendet `not_captured`. Thinking hat `masked_paths: []` und keinen Verlaufsstatus `pending`. `data` des Assistenten bleibt die Antwort. REST liefert weder internes `metadata.thinking` noch Provider-Replay-Blöcke.

`metadata.reasoning` enthält nur `duration_ms` und `kind`. Die Arten sind `summary`, `text`, `progress`, `withheld` und `none`. Eine nicht gemessene Dauer ist null. Die Dauer misst das beobachtete Thinking-Intervall, keine Provider-CPU-Zeit oder abgerechnete Zeit. Inhaltsfreies Reasoning kann auf jeder Stufe bleiben.

Die Capabilities behalten `call_details: 1` und ergänzen `session_show_thinking`, das konfigurierte `session_thinking_stream`, `thinking_stream` und `details_viewer_check`. `thinking_stream` ist nur bei App-Thinking `full`, Modus `live` und ausgeschalteter Viewer-Prüfung true. Live-Text braucht auch die effektive Schrittstufe `full`. Eine fehlende Thinking-Capability bedeutet aus. Sitzungsantworten liefern die Obergrenze in `session.details.thinking`; Zeilendeskriptoren können niedriger liegen. Verlauf, Zeilen, Sitzungsantworten und Chunks tragen `details_revision`. Eine neuere Revision verwirft geladene oder wartende Detailinhalte.

Bei `after_step` verbindet Session die Thinking-Chunks vor dem Maskieren. Exakte Kopien sensibler Zeichenfolgen aus Tool-Argumenten oder Ergebnissen der gesamten Sitzung werden zu `[hidden: sensitive]`, auch Werte aus früheren Turns und privaten Tools. Gespeicherte und aktuelle Markierungen gelten, einschließlich `writeOnly` im Eingabeschema. Markierte Objekte und Arrays liefern ihre enthaltenen Zeichenfolgen. Nur Zeichenfolgen mit mindestens vier Unicode-Codepunkten werden im Text maskiert. Der Vergleich unterscheidet Groß- und Kleinschreibung und normalisiert nicht. Überlappende oder aneinandergrenzende Treffer werden zu einem verborgenen Bereich. Mehr als 10 000 Treffer verbergen den ganzen Text.

REST maskiert die vollständige Erfassung in beiden Stream-Modi. Live-Text in `live` ist unmaskiert. Ein auf Transport-Chunks verteilter Wert wird nach dem Verbinden maskiert. Ein vom Modell umgeschriebener, im erzeugten Text geteilter oder umformulierter Wert wird nicht maskiert. Es gibt keine automatische Erkennung geheimer Werte.

Ein Schritt mit nur Thinking und ohne Antwort, Tool-Aufrufe, Verhaltensrunde oder abschließende Artefaktanzeige erzeugt keine Assistentenzeile, Sichtbarkeitsmarkierung oder Reasoning-Aufzeichnung. Live-Text kann sichtbar gewesen sein, ist nach dem Neuladen aber nicht wiederherstellbar. `after_step` liefert für diesen Schritt Markierungen ohne abschließenden Text.

### Viewer-Prüfung :id=viewer-check

Bei aktivem `details_viewer_check` prüft Session jeden Teil jeder projizierten REST-Zeile mit Akteur und Geltungsbereich des authentifizierten Lesers:

```lua
security.can("session.details.read", "session:<id>", {
    part = part,
    agent_id = agent_id,
    tool_id = tool_id,
    viewer_is_owner = viewer_is_owner,
})
```

`part` ist `arguments`, `result`, `error` oder `timing` für Aufrufzeilen und `thinking` für Assistentenzeilen. `agent_id` bezeichnet den Agenten der Zeile. `tool_id` ist die Tool-Registry-ID; Thinking hat keine. Fehlende IDs werden ausgelassen, sodass Richtlinien ein fehlendes Feld sehen (`nexists`). `viewer_is_owner` vergleicht die Akteur-ID des Lesers mit der Benutzer-ID der Sitzung.

Eine Ablehnung, ein zurückgegebener oder ausgelöster Fehler oder ein fehlender Akteur senkt den Teil auf `none`. Eine Erlaubnis erhöht nie gespeicherte oder aktuelle Grenzen. Entscheidungen werden nur innerhalb derselben Anfrage und Sitzung für dieselben Argumente zwischengespeichert. Die Prüfung gewährt keinen Sitzungszugriff und erweitert keinen Eigentümerzugriff. Sie gilt auch für projizierte `latest_message` und andere REST-Pfade mit Details.

Live-Events tragen nur Deskriptoren, auch bei `full` und `available`. `summary` und `preview` sind null, `has_full` ist false und `masked_paths` ist leer. Thinking- und Fehlertext fehlen; die Dauer ist null. Die maskierte Vorschau einer wartenden Freigabe behält ihre Zustimmungsausnahme. Thinking verwendet effektiv `after_step` mit inhaltsfreien Markierungen und null als Abschlussdauer. Capabilities melden `thinking_stream: false` und behalten den konfigurierten Stream-Modus. Ein geöffnetes Tool- oder Thinking-Feld lädt geprüften REST-Verlauf.

Jede Verlaufsabfrage schreibt einen strukturierten INFO-Eintrag mit Logger `session.details.audit` und Nachricht `history read`. Er enthält genau `reader_id`, `session_id`, `details_revision`, `rows` und `at` (UTC RFC 3339). `rows` zählt zurückgegebene Zeilen nach dem Filtern privater Zeilen, auch null Zeilen. Der Eintrag enthält keine Inhalte oder Teilnamen und sagt nicht, welches Feld geöffnet wurde. In Session 0.9.0 lässt ein Protokollierungsfehler die Abfrage nicht scheitern. Ab Session 0.9.1 scheitert die Abfrage mit HTTP 500 und liefert keinen Verlauf, wenn der Eintrag nicht geschrieben werden kann. Bei ausgeschalteter Prüfung gibt es keinen Eintrag. Eine projizierte letzte Zeile allein ist kein Verlaufs-Audit.

### Upgrade und Rollback

Verwenden Sie für Release 2 Session 0.9.0, Web Host 1.0.75 (npm-Pakete 0.0.75), `wippy/llm` 0.5.31 und `wippy/agent` 0.5.18. Installieren Sie den Host mit geprüftem Laden der Details, bevor Sie `details_viewer_check` aktivieren. Web Host 1.0.74 und ältere Versionen zeigen erlaubte Live-Tool-Inhalte bei aktiver Prüfung bis zu einer Verlaufsabfrage als nicht verfügbar. Bei einer älteren Session bleibt Provider-Thinking aus, wenn `session_show_thinking` fehlt.

Für das Upgrade auf Release 2 fixieren Sie `wippy/llm` 0.5.31, `wippy/agent` 0.5.18 und Session 0.9.0. Wechseln Sie mit der App zum Facade-Release, das Web Host 1.0.75 bereitstellt. Session und Host können in beliebiger Reihenfolge wechseln. Web Host 1.0.75 mit Session 0.8.x zeigt kein Provider-Thinking. Web Host 1.0.74 mit Session 0.9.0 ignoriert die Thinking-Chunks und -Felder. Aktivieren Sie `session_show_thinking` und `details_viewer_check` zuletzt, nachdem Web Host 1.0.75 die App bereitstellt.

Session 0.9.0 liest `SESSION_SHOW_TOOL_DETAILS` nicht mehr. Eine App, die diese Umgebungsvariable gesetzt hat, muss stattdessen den Paketparameter `session_show_tool_details` setzen. Session 0.8.x liest diesen Parameter ebenfalls, sodass die App vor dem Upgrade umstellen kann.

Schalten Sie beim Rollback von Release 2 zuerst die Einstellungen mit `session_show_thinking: none` und `details_viewer_check: false` aus. Wechseln Sie dann mit der Facade zurück zum Release, das Web Host 1.0.74 bereitstellt. Setzen Sie alle `@wippy-fe/*`-Abhängigkeiten auf `^0.0.74` zurück und führen Sie einen sauberen Frontend-Neubuild durch. Fixieren Sie danach Session 0.8.2, `wippy/agent` 0.5.17 und `wippy/llm` 0.5.30 mit ihren Lock-Hashes.

Die folgende Reihenfolge für Installation und Rollback gilt für Release 1.

Installieren Sie zuerst Web Host 1.0.74, dann Session 0.8.0 und zuletzt Agent 0.5.17. Apps, die gespeicherte Aufrufwerte außerhalb des Chats anzeigen, müssen `session_show_tool_details: full` setzen, um erlaubte Werte weiter zu sehen. Private Tools und sensible Felder bleiben verborgen.

Für ein Rollback setzen Sie zuerst Agent auf 0.5.16, dann Session auf 0.7.4 und bauen danach die Verbraucher neu. Session 0.7.4 ignoriert gespeicherte Detailmarkierungen. Das Rollback entfernt die Korrekturen gegen Datenlecks, die Regeln für private Tools und die Ablehnung durch `all_strict`. Die Anzeigegarantien von Release 1 entfallen ebenfalls. Das Rollback senkt die Sicherheit.

## Einstellungen für die Tool-Freigabe

Die native Freigabe ist nur mit `enforce` und dem Freigabe-Trait des aktiven Agenten an. `off` überspringt die Freigabeprüfung und protokolliert übersprungene Prüfungen. Trait-Validierung, gespeicherte Aktivierung und Artefaktisolation bleiben bestehen. Ungültige Trait-Optionen, auch unbekannte Schlüssel, beenden den Turn mit `tool_approval_config_invalid` vor dem Modellaufruf.

```yaml
traits:
  - id: wippy.session.traits:tool_approval
    context:
      require: marked
      approve_all: "off"
      timeout_seconds: 900
      max_requests_per_turn: 10
```

| Option | Standard | Werte |
|---|---|---|
| `require` | `marked` | `marked`, `all`, `all_strict` |
| `approve_all` | `off` | `off`, `batch`, `tool`, `session` |
| `timeout_seconds` | 900 | 30 bis 3600 |
| `max_requests_per_turn` | 10 | 1 bis 50 |
