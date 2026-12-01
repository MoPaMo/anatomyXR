# Testanleitung Meilenstein 6 – Ausbau

**Abnahmekriterium:** Alle Regionen ladbar, Speicher und fps bleiben im Rahmen.

## Was neu ist

### Regionen

| Region | Muskeln | Knochen als Referenz | Dreiecke |
| --- | --- | --- | --- |
| Schulter | 15 | Scapula, Clavicula, Humerus, Sternum, Rippen 1–9, C1–Th12 | 170.608 |
| Arm | 23 (Oberarm, Unterarm) | Scapula, Humerus, Radius, Ulna, Hand | 86.254 |
| Hüfte | 12 (Gesäß, pelvitrochantär, Iliopsoas) | Os coxae, Kreuzbein, Th12–L5, Femur | 54.758 |
| Bein | 26 (Oberschenkel, Unterschenkel) | Os coxae, Femur, Patella, Tibia, Fibula, Fuß | 118.566 |
| Rumpf | 10 (Rücken, äußere Bauchwand, Zwerchfell) | Wirbelsäule, Rippen, Sternum, Becken, Hinterhaupt | 193.276 |

- Alle Inhalte sind vorbefüllt und **unbestätigt**.
- Es wird immer nur eine Region geladen; beim Wechsel wird die alte freigegeben.
- Große Regionen (Bein, Rumpf, Hüfte, Arm) starten verkleinert, damit sie auf einen Tisch passen.

**BodyParts3D 4.0 fehlen:** M. latissimus dorsi, M. rectus abdominis, M. obliquus internus abdominis, M. transversus abdominis und M. quadratus lumborum. Der Rumpf ist deshalb unvollständig. Hand- und Fußmuskeln sind noch nicht aufgenommen.

### Verwaltung am iPhone

Erreichbar über **Menü** › „Lernstand & Belegung“ oder das Zahnrad oben rechts in der Hand-Ansicht. Diese Seite ist eine normale Bildschirmseite und in der Brille nicht lesbar; **Menü** führt zurück.

- **Lernstand:** Anzahl gelernter Muskeln, Karten, heute fällig. **Exportieren** erzeugt eine JSON-Datei (Teilen-Menü, z. B. in Dateien sichern). **Importieren** ersetzt den Lernstand nach Rückfrage. **Zurücksetzen** löscht ihn.
- **Tastenbelegung** je Modus:
  - Zeile antippen, dann die Taste am Controller drücken. Für eine Kombination hältst du die andere Taste dabei gedrückt.
  - Ist die Taste schon belegt, tauschen beide Aktionen.
  - „kurz/lang“ schaltet die Druckart um.
  - „Standardbelegung wiederherstellen“ setzt den Modus zurück.
- **Controller-Diagnose** wie in Meilenstein 1.
- **Über AnatomyXR:** Lizenzangabe BodyParts3D (CC BY 4.0), Hinweis auf unbestätigte Inhalte und fehlende Muskeln.

### Nicht umgesetzt

- FSRS ist im Plan optional, SM-2 bleibt aktiv.

## Test

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | **Menü** › Region › ←→ durch alle fünf Regionen, jeweils ein paar Sekunden ansehen | Jede Region lädt in unter etwa einer Sekunde, steht am selben Platz, keine Fehler-Vibration |
| 2 | In jeder Region kurz Inspizieren: ein paar Muskeln anvisieren, drehen, zoomen | Namen erscheinen, Bewegung flüssig |
| 3 | In der Brille 2–3 Minuten in der größten Region (Rumpf) bleiben | Kein Ruckeln; iPhone wird höchstens warm |
| 4 | Lernstand exportieren, zurücksetzen, wieder importieren | Zahlen vorher = nachher |
| 5 | Belegungs-Editor: in „Abfragen“ Nochmal auf X legen, ausprobieren, zurücksetzen | Neue Belegung wirkt sofort, Schwer liegt danach auf B, Zurücksetzen stellt alles her |
| 6 | Über-Seite öffnen | Lizenzangabe und Liste fehlender Muskeln |

Falls eine Region ruckelt, sag mir welche. Dann reduziere ich dort die Dreiecke.

## Rückmeldung

1. Abnahme ja oder nein: alle Regionen ladbar, flüssig?
2. Welche Region ruckelt oder ist zu groß/klein beim Start?
3. Sollen Hand- und Fußmuskeln als eigene Regionen dazukommen?
