# Projektplan: AnatomyXR – Muskel-Lern-App (Swift/ARKit)

Nov 30, 2026 · @Moritz

## Ziel & Annahmen

Native iOS-App (Swift), die die Skelettmuskulatur als 3D-Modell in AR zeigt und in drei Modi nutzbar ist: **Lernen**, **Inspizieren**, **Abfragen** (Spaced Repetition wie Anki). Bedienung komplett per Gamepad, weil das iPhone in der Brille steckt und der Touchscreen nicht erreichbar ist. Nur für den Eigengebrauch, kein App-Store-Release.

Annahmen (vor Meilenstein 1 prüfen):

- **Hardware:** iPhone steckt in einem Headset-Halter (Cardboard-Typ) mit Linsen. Das iPhone bewegt sich mit dem Kopf, ARKit-Tracking (6DoF) funktioniert also direkt.
- **Fallback-Modus:** Dieselbe App läuft auch im Mono-Modus in der Hand (ohne Brille), mit Touch und Gamepad. Das ist auch der Entwicklungs- und Testmodus.
- **Controller:** Der Anki-Controller verbindet sich per Bluetooth als „Xbox Controller“ und wird vom GameController-Framework als `GCController` mit `extendedGamepad`-Profil erkannt.
- **Ziel-iOS:** iOS 18 oder neuer, aktuelles iPhone mit LiDAR optional (nicht vorausgesetzt).
- **Sprache der Inhalte:** Latein (Terminologia Anatomica) als Hauptname, Deutsch als Zweitname. UI auf Deutsch.

## Tech-Stack & Architektur

SwiftUI für Menüs und Overlays, ARKit für Tracking, SceneKit für das 3D-Rendering, GameController für Eingaben, SwiftData für den Lernstand. SceneKit statt RealityKit, weil der Stereo-Modus zwei Kameras auf dieselbe Szene braucht – das ist mit `SCNRenderer` direkt machbar, mit RealityKit/`ARView` nicht.

| Modul | Aufgabe | Framework |
| --- | --- | --- |
| `AnatomyStore` | Lädt Modelle + Metadaten, liefert Muskel-Nodes nach ID, Region, Schicht | SceneKit, Codable |
| `ARSessionController` | World-Tracking, Ebenenerkennung, Modell im Raum verankern | ARKit |
| `StereoRenderer` | Rendert Kamerabild + Szene je Auge nebeneinander | SceneKit, Metal |
| `InputRouter` | Übersetzt Gamepad-Tasten in App-Aktionen, je nach aktivem Modus | GameController |
| `GazeSelector` | Fadenkreuz in Bildmitte, Hit-Test auf Muskeln | SceneKit |
| `SRSScheduler` | Karten fällig stellen, Bewertung verarbeiten | Swift, SwiftData |
| `ModeCoordinator` | Zustand Lernen / Inspizieren / Abfragen, Übergänge | SwiftUI, Observation |
| `HUD` | Texte, Karteninhalt, Fortschritt – als 3D-Panel in der Szene, nicht als 2D-Overlay | SceneKit |

Das HUD muss in der Szene liegen (z. B. `SCNPlane` mit gerenderter SwiftUI-Textur), sonst erscheint es im Stereo-Modus nur für ein Auge oder falsch platziert.

## Daten-Pipeline

Quelle ist BodyParts3D 4.0 (Database Center for Life Science, CC BY 4.0), Datei `isa_BP3D_4.0_obj_99.zip` von der [Download-Seite](https://dbarchive.biosciencedbc.jp/en/bodyparts3d/download.html). Jede Struktur ist eine eigene OBJ-Datei, benannt nach ihrer FMA-ID; Namen und Hierarchie stehen in `isa_parts_list_e.txt` und `isa_element_parts.txt`.

1. **Download & Auswahl** (Python-Skript `tools/import_bp3d.py`): Zip laden, über die IS-A-Hierarchie alle Skelettmuskeln herausfiltern, dazu die Knochen als Referenzschicht.
2. **Aufbereitung** (Python mit `trimesh` oder Blender headless): Einheiten mm → m, Koordinatensystem auf SceneKit (Y oben) drehen, Normalen prüfen, pro Muskel ein benannter Node mit der FMA-ID als Name.
3. **Export** als eine `.usdz` oder `.scn` pro Körperregion (z. B. Schulter, Arm, Hüfte, Bein, Rumpf), damit nicht das ganze Modell auf einmal geladen wird. Ziel: < 300k Dreiecke gleichzeitig sichtbar.
4. **Metadaten** in `muscles.json`, ein Eintrag pro Muskel:

```json
{
  "id": "FMA_PLATZHALTER",
  "latin": "M. biceps brachii",
  "german": "Zweiköpfiger Armmuskel",
  "region": "oberarm",
  "layer": 2,
  "origin": "...",
  "insertion": "...",
  "innervation": "N. musculocutaneus",
  "action": "...",
  "meshNodes": ["FMA...", "FMA..."],
  "verified": false
}
```

`meshNodes` deckt ab, dass ein Muskel in BodyParts3D aus mehreren Teilen (Köpfe, Seiten) bestehen kann. Die Inhaltsfelder (Ursprung, Ansatz, Innervation, Funktion) darf Claude Code vorbefüllen, aber mit `verified: false`. Ich prüfe sie gegen mein Lehrbuch und setze sie dann auf `true`. Die App zeigt unbestätigte Einträge mit einem Hinweis an.

Alternative Quelle bei schlechter Muskelqualität: Open 3D Model von anatomytool.org (CC BY-SA, u. a. mit neu modellierten Sehnen und Bursae).

## Modi

Alle drei Modi teilen dieselbe Szene; sie unterscheiden sich nur darin, was hervorgehoben wird, was das HUD zeigt und wie die Tasten belegt sind.

**Lernen** – geführter Durchgang durch eine Region.

- Region wählen (z. B. Schulter). Die App führt Muskel für Muskel durch, von oberflächlich nach tief.
- Aktueller Muskel ist farbig hervorgehoben, Rest halbtransparent. HUD zeigt Name, Ursprung, Ansatz, Innervation, Funktion.
- Weiter/zurück per Controller. Abgeschlossene Muskeln werden als Karten ins Abfrage-Deck aufgenommen.

**Inspizieren** – freie Erkundung.

- Modell drehen, skalieren, verschieben per Stick; Schichten (Knochen, tiefe/oberflächliche Muskeln) ein-/ausblenden.
- Fadenkreuz in Bildmitte: der anvisierte Muskel wird umrandet, ein kurzes Label erscheint. Taste drückt = Detailkarte.
- Muskel ausblenden/isolieren, um tiefere Schichten zu sehen.

**Abfragen** – Spaced Repetition.

- Kartentypen: (A) Muskel ist hervorgehoben → Namen nennen; (B) Name wird gezeigt → Muskel mit dem Fadenkreuz finden und bestätigen; (C) Muskel hervorgehoben → Innervation/Funktion nennen.
- Ablauf wie Anki: Frage → Aufdecken → Bewertung Nochmal / Schwer / Gut / Leicht.
- Bei Typ B prüft die App selbst, ob der richtige Muskel anvisiert wurde, und schlägt eine Bewertung vor.
- Scheduling: zuerst SM-2 (einfach, gut getestet), FSRS als spätere Option. Lernstand lokal in SwiftData, Export/Import als JSON.

## Controller-Steuerung

Die Belegung ist frei konfigurierbar, weil unklar ist, welche Xbox-Tasten der Anki-Controller tatsächlich sendet. Erster Schritt ist deshalb ein **Diagnose-Bildschirm**, der jede empfangene Eingabe live anzeigt (über `GCController.physicalInputProfile` und `valueChangedHandler`). Danach wird die Belegung in einem Einstellungs-Screen per „Taste drücken zum Zuweisen“ gesetzt und gespeichert.

Standardbelegung für ein volles Xbox-Profil:

| Taste | Abfragen | Inspizieren | Lernen |
| --- | --- | --- | --- |
| A | Aufdecken / Gut | Detailkarte öffnen | Weiter |
| B | Nochmal | Zurück / schließen | Zurück |
| X | Schwer | Muskel ausblenden | Muskel isolieren |
| Y | Leicht | Schicht wechseln | Schicht wechseln |
| Linker Stick | – | Modell drehen | Modell drehen |
| Rechter Stick | – | Zoom / Verschieben | Zoom |
| D-Pad | – | Nächster/vorheriger Muskel | Region wechseln |
| Menu | Modus-Menü | Modus-Menü | Modus-Menü |
| View | Modell neu platzieren | Modell neu platzieren | Modell neu platzieren |

Wichtig für die Umsetzung:

- Hat der Anki-Controller nur wenige Tasten, muss jede Aktion auch mit 4 Tasten erreichbar sein (z. B. langer Druck = Menü).
- Die Home-/Xbox-Taste kann iOS für Systemgesten belegen; nicht verwenden.
- `UIApplication.shared.isIdleTimerDisabled = true` während einer Session, sonst geht der Bildschirm in der Brille aus (Gamepad-Eingaben zählen nicht als Berührung).
- Kurzes haptisches oder akustisches Feedback bei jeder erkannten Taste, da man in der Brille nicht auf den Controller sieht.

## Stereo-Rendering

Das ist der technisch schwierigste Teil, weil iOS keinen fertigen Stereo-Modus für ARKit hat. Ansatz:

1. `ARSession` mit `ARWorldTrackingConfiguration` läuft ohne eigene View; pro Frame kommen Kamerapose und Kamerabild.
2. Zwei `SCNRenderer` auf dieselbe `SCNScene`, je eine Kamera um ± IPD/2 (Standard 32 mm, einstellbar) seitlich zur ARKit-Kamerapose versetzt.
3. Ein `MTKView` im Querformat rendert links und rechts je einen Viewport: zuerst das Kamerabild als Hintergrund, dann die Szene.
4. Optionaler Linsenentzerrungs-Pass (Barrel Distortion) als Metal-Shader, Parameter pro Headset einstellbar. Prüfen, ob sich dafür der Distortion-Teil des Open-Source Google Cardboard SDK nutzen lässt – aber nur der, das Tracking kommt weiter von ARKit.

Einschränkung: Das Kamerabild ist mono, nur die Muskeln sind echt stereoskopisch. Deshalb zusätzlich ein **VR-Hintergrund** (dunkler Raum statt Kamerabild) als umschaltbare Option.

Ziel: stabile 60 fps im Stereo-Modus. Die Stereo-Ausgabe kommt erst in Meilenstein 5; bis dahin wird alles im Mono-Modus mit normalem `ARSCNView` entwickelt, damit die Pipeline-Risiken getrennt bleiben.

## Meilensteine

Strikt in dieser Reihenfolge; jeder Meilenstein endet mit einem lauffähigen Build auf dem iPhone und wird erst nach meiner Abnahme abgeschlossen.

1. **Controller-Diagnose** – leere App, die den Anki-Controller erkennt und jede Eingabe anzeigt.
   - Abnahme: Ich sehe für jede physische Taste, welches Element ankommt.
2. **Daten-Pipeline** – Import-Skript, eine Region (Schulter) als Asset, `muscles.json` mit den Schultermuskeln.
   - Abnahme: Asset öffnet sich in Xcode/Reality Converter, Muskeln sind korrekt benannt und ausgerichtet.
3. **Inspizieren (mono)** – `ARSCNView`, Modell auf Tisch platzieren, drehen/zoomen per Controller, Fadenkreuz-Auswahl mit Label, Schichten.
   - Abnahme: Ich kann jeden Schultermuskel mit dem Controller anvisieren und benennen lassen.
4. **Abfragen + Lernen (mono)** – SM-2-Scheduler, SwiftData, Kartentypen A–C, Lern-Durchgang, HUD als 3D-Panel.
   - Abnahme: Eine komplette Abfrage-Session nur mit dem Controller, Lernstand bleibt nach Neustart erhalten.
5. **Stereo-Modus** – `StereoRenderer`, IPD- und Distortion-Einstellungen, VR-Hintergrund.
   - Abnahme: 10 Minuten in der Brille ohne Ruckeln, Muskeln wirken räumlich.
6. **Ausbau** – restliche Regionen, Belegungs-Editor, Export/Import des Lernstands, optional FSRS.
   - Abnahme: alle Regionen ladbar, Speicher und fps bleiben im Rahmen.

## Risiken & offene Fragen

| Risiko | Folge | Gegenmaßnahme |
| --- | --- | --- |
| Anki-Controller sendet nur wenige oder ungewöhnliche Tasten | Standardbelegung passt nicht | Meilenstein 1 zuerst, Belegung konfigurierbar |
| Stereo-Rendering zu langsam | Ruckeln, Übelkeit in der Brille | Polygonbudget pro Region, VR-Hintergrund ohne Kamerabild, notfalls 30 fps Kamerabild + 60 fps Szene |
| BodyParts3D-Muskeln ungenau oder unvollständig | Falsche Formen/Ansätze | Abgleich mit Lehrbuch, Open 3D Model als Ersatzquelle |
| Falsche Inhalte in `muscles.json` | Ich lerne Fehler | Feld `verified`, Hinweis in der App, Prüfung durch mich |
| Geräteinstallation | App läuft nach 7 Tagen ab (kostenlose Apple-ID) | Regelmäßig neu aus Xcode installieren oder bezahlten Developer-Account nutzen |

Offene Fragen:

- Welches Headset genau? (Sichtfeld, Linsen, Platz für das iPhone, Zugang zur Kamera)
- Wie viele Tasten hat der Anki-Controller wirklich?
- Welche Regionen zuerst – passend zum aktuellen Lernstoff?

**Lizenz:** BodyParts3D steht unter CC BY 4.0; ein „Über“-Screen nennt © The Database Center for Life Science mit Link zur Lizenz. Bei Nutzung von Open 3D Model oder Z-Anatomy gilt CC BY-SA – für Eigengebrauch unproblematisch, bei Weitergabe Share-Alike beachten.

## Anweisungen an Claude Code

Diesen Abschnitt als Einstieg in `CLAUDE.md` übernehmen:

- Lies zuerst den ganzen Plan. Arbeite nur am aktuellen Meilenstein und hör nach dessen Abnahmekriterium auf.
- Xcode-Projekt per Swift Package / `xcodegen` anlegen, damit die Projektdatei versionierbar bleibt. Git-Commit nach jedem Teilschritt.
- Keine Abhängigkeiten außer Apple-Frameworks, außer ich stimme zu. Python-Tools unter `tools/` mit eigener `requirements.txt`.
- Alles, was echte Hardware braucht (Controller, ARKit, Brille), kann ich nur selbst testen: Schreib mir am Ende jedes Meilensteins eine kurze Testanleitung.
- Anatomische Inhalte nie als gesichert markieren; `verified` bleibt `false`, bis ich es ändere.
- Bei Unklarheiten zum Headset oder Controller fragen, nicht raten.
