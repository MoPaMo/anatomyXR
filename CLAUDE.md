# AnatomyXR – Hinweise für Claude Code

Der vollständige Plan steht in [`docs/Projektplan.md`](docs/Projektplan.md).

## Anweisungen (aus dem Projektplan)

- Lies zuerst den ganzen Plan. Arbeite nur am aktuellen Meilenstein und hör nach dessen Abnahmekriterium auf.
- Xcode-Projekt per Swift Package / `xcodegen` anlegen, damit die Projektdatei versionierbar bleibt. Git-Commit nach jedem Teilschritt.
- Keine Abhängigkeiten außer Apple-Frameworks, außer ich stimme zu. Python-Tools unter `tools/` mit eigener `requirements.txt`.
- Alles, was echte Hardware braucht (Controller, ARKit, Brille), kann ich nur selbst testen: Schreib mir am Ende jedes Meilensteins eine kurze Testanleitung.
- Anatomische Inhalte nie als gesichert markieren; `verified` bleibt `false`, bis ich es ändere.
- Bei Unklarheiten zum Headset oder Controller fragen, nicht raten.

## Stand der Meilensteine

| # | Meilenstein | Stand |
| --- | --- | --- |
| 1 | Controller-Diagnose | abgenommen am 30.11.2026, Ergebnis: [Controller-Befund](docs/Controller-Befund.md) |
| 2 | Daten-Pipeline | abgenommen am 30.11.2026 (Schulter, ohne M. latissimus dorsi – fehlt in BodyParts3D) |
| 3 | Inspizieren (mono) | freigegeben am 30.11.2026 („weiter mit VR“); Rückmeldung: Muskeln flackern an Kontaktstellen und sind alle gleich rot |
| 5 | Stereo-Modus | umgesetzt, wartet auf Abnahme ([Testanleitung](docs/Testanleitung-M5.md); Headset: Gear VR, siehe [docs/Headset.md](docs/Headset.md)) |
| 4 | Abfragen + Lernen | umgesetzt am 01.12.2026 auf Wunsch des Nutzers vor der Abnahme von 5, wartet auf Abnahme ([Testanleitung](docs/Testanleitung-M4.md)) |
| 6 | Ausbau | umgesetzt am 01.12.2026, wartet auf Abnahme ([Testanleitung](docs/Testanleitung-M6.md)); FSRS (optional) nicht umgesetzt |

Reihenfolge geändert am 30.11.2026 auf Wunsch des Nutzers: 3 → 5 → 4 → 6. Deshalb schon in Meilenstein 3 alles Sichtbare (Fadenkreuz, Label, Detailkarte, Status) als 3D-Panel in der Szene bauen, nicht als 2D-Overlay.

Diese Tabelle nach jeder Abnahme aktualisieren.

## Projektaufbau

- `project.yml` – xcodegen-Spezifikation. Die `.xcodeproj` wird daraus erzeugt und ist nicht im Git.
- `Config/AnatomyXR.xcconfig` – Bundle-ID-Präfix; bindet die lokale, nicht versionierte `Config/Local.xcconfig` ein (Team-ID).
- `AnatomyXR/` – App-Quellen (SwiftUI, iOS 18+, nur iPhone).
  - `App/` – Einstieg, `AppModel` (Modus-Menü, Lernen/Inspizieren/Abfragen, Regionswechsel, Tastenbelegung je Kontext, Belegungs-Aufnahme), Wurzel-View (Szene Hand/Brille oder Verwaltung).
  - `Input/` – `ControllerHub` (einzige Stelle, die GameController ausliest, verteilt an Zuhörer), `InputRouter` (Tasten → `InputAction` über `ButtonInterpreter`), `InputFeedback` (Vibration/Klick). `Diagnostics/` ist der Diagnose-Screen aus Meilenstein 1.
  - `Scene/` – `AnatomyScene` (gemeinsame Szene aller Modi: Modell, HUD am Kopf-Knoten, AR-Sitzung, Logik pro Frame, Regionswechsel; Zielen/Platzieren per Strahl aus der Kopfmitte – unabhängig von der Darstellung; zeigt je `Presentation` Inspizieren, Lernen oder Abfragen), `MonoController`/`MonoScreen` (Hand mit ARSCNView), `AnatomyModel` (USDZ laden, Farbe je Muskel, `ModelAppearance` anwenden), `HUD` (Panels als SCNPlane mit SwiftUI-Textur: Status, Label, Detail-/Lern-/Abfragekarte, Modus-Menü, Brillen-Einstellungen, Testgitter).
  - `Stereo/` – Brille: `StereoController` (MTKView; je Auge Kamerafenster + eigener `SCNRenderer` mit ±IPD/2, dann Linsen-Gegenverzerrung), `StereoShaders.metal.txt` (zur Laufzeit übersetzt, damit der Build keinen Metal-Compiler braucht).
  - `Data/` – `DeckStore` (Lernstand in SwiftData, Export/Import JSON), `BindingProfileStore` und `StereoSettingsStore` (UserDefaults).
  - `Manage/` – Verwaltung am iPhone (2D): Lernstand, `BindingEditorView`, Controller-Diagnose, `AboutView` (Lizenz).
  - `Resources/Anatomy/` – `muscles.json` (Inhalte, von Hand gepflegt), `bones.json` und `regions.json` (von der Pipeline geschrieben) und je Region ein `.usdz` (Schulter, Arm, Hüfte, Bein, Rumpf; von `tools/import_bp3d.py` erzeugt, eingecheckt). Knoten heißen nach FMA-ID, z. B. `/Schulter/Muskeln/FMA34680`.
- `Packages/AnatomyCore/` – lokales Swift-Package mit der plattformunabhängigen Logik (nur `Foundation`, Swift 6) und deren Tests: `Anatomy/` (Katalog aus muscles.json/bones.json, `MusclePalette`), `Input/` (Diagnose, `GameButton`, `InputAction`, `DefaultBindings` je Modus, `ButtonInterpreter`, `BindingProfile`), `Inspect/` (`InspectState`), `SRS/` (`SM2`, `Deck`, `QuizSession`), `Modes/` (`LearnSession`, `ModeMenu`, `ModelAppearance`), `Anatomy/RegionInfo`, `Stereo/` (`StereoSettings`, `StereoLayout` – Referenz der Shader-Mathematik, `StereoSettingsEditor`).
- `docs/` – Plan und Testanleitungen.
- `tools/` – Daten-Pipeline (Python, eigene `requirements.txt`), Regionsdefinitionen, Inventar aller BodyParts3D-Muskeln/-Knochen, Browser-Vorschau, `check_assets.swift`. Details in `tools/README.md`.

## Bauen

```sh
brew install xcodegen          # einmalig
cp Config/Local.xcconfig.example Config/Local.xcconfig   # Team-ID eintragen
xcodegen generate
open AnatomyXR.xcodeproj
```

Tests: `swift test --package-path Packages/AnatomyCore` (macOS oder Linux).

Die App läuft im Swift-5-Modus mit `SWIFT_STRICT_CONCURRENCY=complete`, damit Concurrency-Hinweise nur Warnungen sind. Auf Swift 6 umstellen, sobald sie warnungsfrei baut (siehe Warnungsliste im CI-Lauf).

### CI (GitHub Actions)

`.github/workflows/build.yml` läuft bei Änderungen an Code, Package, `Config/` oder `project.yml`:

1. `core-tests` – `swift test` im Container `swift:6.2-noble`.
2. `ios-build` – `macos-latest`: zuerst `swift tools/check_shaders.swift` (übersetzt die Stereo-Shader mit Metal) und `swift tools/check_assets.swift` (lädt jede Region mit SceneKit, gleicht `meshNodes` mit den Knoten ab, prüft Y oben), dann xcodegen, `xcodebuild` Release für `generic/platform=iOS` ohne Signierung, Artefakt `AnatomyXR-<run>` mit `AnatomyXR.ipa` (14 Tage). Compiler-Warnungen stehen in der Zusammenfassung des Laufs, bei Fehlschlag zusätzlich das Build-Log als Artefakt.

Der Nutzer installiert die IPA mit Sideloadly/AltStore (sein Mac ist zu alt für aktuelles Xcode), siehe Testanleitung.

### Cloud-Sessions ohne Mac

Xcode, iOS-SDK und Simulator fehlen dort. Vorgehen:

- AnatomyCore lokal testen: Swift-Toolchain für Linux von swift.org laden, `swift test --package-path Packages/AnatomyCore`.
- App-Code (SwiftUI, GameController, ARKit) nach dem Push über CI prüfen: `gh api "repos/MoPaMo/anatomyXR/actions/runs?head_sha=<sha>"`, dann `…/actions/runs/<id>/jobs` und bei Fehlern `…/actions/jobs/<job-id>/logs`.
- Was auf echter Hardware laufen muss, bleibt ungeprüft; das dem Nutzer klar sagen.

## Konventionen

- UI-Texte auf Deutsch, Code und Bezeichner auf Englisch.
- Logik ohne UIKit/GameController-Abhängigkeit gehört nach `Packages/AnatomyCore` (nur `Foundation`), damit sie überall testbar bleibt. Die App-Schicht übersetzt nur zwischen Apple-Frameworks und diesen Typen.
- Die Home-/Xbox-Taste nicht belegen (iOS-Systemgesten).
- Anatomie-Inhalte nur in `muscles.json` pflegen; das Import-Skript liest sie, schreibt sie aber nie. Assets nach jeder Änderung an Regionen oder `meshNodes` neu bauen (`build` ist reproduzierbar, unveränderte Inhalte ergeben byte-gleiche Dateien).
- Koordinaten: Meter, Y oben, Vorderseite +Z, rechte Körperseite −X; alle Regionen teilen ein Körper-Koordinatensystem, nur die Wurzel jeder Region ist in den Ursprung verschoben.
- Menü kurz öffnet das Modus-Menü in der Szene (Lernen, Inspizieren, Abfragen, Region, Brille, Verwaltung), Menü lang stellt das Modell neu ab. Alles, was in der Brille sichtbar sein muss, als HUD-Panel in `AnatomyScene` bauen, nie als 2D-Overlay. Nur die Verwaltung (`Manage/`) ist bewusst eine 2D-Seite für die Hand.
- Tastenbelegungen nie hart im App-Code abfragen, sondern als `InputAction` in `DefaultBindings` und über `BindingProfile` – sonst greift der Belegungs-Editor nicht.
- Shader-Änderungen in `StereoShaders.metal.txt` und `StereoLayout` (AnatomyCore) gemeinsam halten; die Tests prüfen die Mathematik, CI die Übersetzung.
