---
title: "Sitzungen"
description: "Tool-Details, Freigaberegeln und Kompatibilität in Release 1."
---

# Sitzungen

## Details zu Tool-Aufrufen

Release 1 liefert Details zu Tool-Aufrufen mit Session 0.8.0 und Web Host 1.0.74. Verwenden Sie bei aktiver Tool-Freigabe Agent 0.5.17. Die Anzeige von Thinking, `thinking_display` und die Viewer-Prüfung gehören zu Release 2 und sind in Release 1 nicht verfügbar.

Setzen Sie die Anforderungen an der Abhängigkeit `wippy/session`. Der Host liest die Einstellungen aus `GET /api/v1/sessions/capabilities`. Eine eigene Facade-Einstellung gibt es nicht.

| Anforderung | Umgebungsvariable | Standard | Werte |
|---|---|---|---|
| `session_show_tool_details` | `SESSION_SHOW_TOOL_DETAILS` | `none` | `none`, `summary`, `full` |
| `tool_approval_enforcement` | `SESSION_TOOL_APPROVAL_ENFORCEMENT` | `enforce` | `enforce`, `off` |

Bei `session_show_tool_details` gelten der boolesche Wert `true` und die Zeichenfolge `"true"` als `full`. `false` und `"false"` gelten als `none`. Ein fehlender Wert verwendet `none` ohne Warnung. Leere oder ungültige Werte verwenden `none` und erzeugen beim Einlesen eine Warnung. Groß- und Kleinschreibung sind relevant. Leerzeichen werden nicht entfernt. Bei `tool_approval_enforcement` gilt jeder Wert außer `off` als `enforce`.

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

### Upgrade und Rollback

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
