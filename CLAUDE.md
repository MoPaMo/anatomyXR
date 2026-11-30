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
| 4 | Abfragen + Lernen | offen – nach 5, dann gleich für die Brille |
| 6 | Ausbau | offen |

Reihenfolge geändert am 30.11.2026 auf Wunsch des Nutzers: 3 → 5 → 4 → 6. Deshalb schon in Meilenstein 3 alles Sichtbare (Fadenkreuz, Label, Detailkarte, Status) als 3D-Panel in der Szene bauen, nicht als 2D-Overlay.

Diese Tabelle nach jeder Abnahme aktualisieren.

## Projektaufbau

- `project.yml` – xcodegen-Spezifikation. Die `.xcodeproj` wird daraus erzeugt und ist nicht im Git.
- `Config/AnatomyXR.xcconfig` – Bundle-ID-Präfix; bindet die lokale, nicht versionierte `Config/Local.xcconfig` ein (Team-ID).
- `AnatomyXR/` – App-Quellen (SwiftUI, iOS 18+, nur iPhone).
  - `App/` – Einstieg, `AppModel` (verbindet Eingaben, Modi, Inhalte), Wurzel-View.
  - `Input/` – `ControllerHub` (einzige Stelle, die GameController ausliest, verteilt an Zuhörer), `InputRouter` (Tasten → `InputAction` über `ButtonInterpreter`), `InputFeedback` (Vibration/Klick). `Diagnostics/` ist der Diagnose-Screen aus Meilenstein 1.
  - `Inspect/` – Inspizieren-Modus: `InspectScene` (Szene, Modell, HUD am Kopf-Knoten, AR-Sitzung, Logik pro Frame; Zielen/Platzieren per Strahl aus der Kopfmitte – unabhängig von der Darstellung), `InspectController` (Mono-Darstellung mit ARSCNView), `AnatomyModel` (USDZ laden, Farbe je Muskel, Hervorhebung), `HUD` (Panels als SCNPlane mit SwiftUI-Textur, auch Brillen-Einstellungen und Testgitter).
  - `Stereo/` – Brille: `StereoController` (MTKView; je Auge Kamerafenster + eigener `SCNRenderer` mit ±IPD/2, dann Linsen-Gegenverzerrung), `StereoShaders.metal.txt` (zur Laufzeit übersetzt, damit der Build keinen Metal-Compiler braucht), `StereoSettingsStore` (UserDefaults).
  - `Resources/Anatomy/` – `muscles.json` (Inhalte, von Hand gepflegt) und je Region ein `.usdz` (von `tools/import_bp3d.py` erzeugt, eingecheckt). Knoten heißen nach FMA-ID, z. B. `/Schulter/Muskeln/FMA34680`.
- `Packages/AnatomyCore/` – lokales Swift-Package mit der plattformunabhängigen Logik (nur `Foundation`, Swift 6) und deren Tests: `Anatomy/` (Katalog aus muscles.json/bones.json, `MusclePalette`), `Input/` (Diagnose, `GameButton`, `InputAction`, `DefaultBindings` für Inspizieren und Einstellungen, `ButtonInterpreter`), `Inspect/` (`InspectState`), `Stereo/` (`StereoSettings`, `StereoLayout` – Referenz der Shader-Mathematik, `StereoSettingsEditor`).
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
- Menü-Taste schaltet Modell › Brillen-Einstellungen › Diagnose durch. Neue Bildschirmelemente immer als HUD-Panel in `InspectScene` bauen, nie als 2D-Overlay (in der Brille unsichtbar).
- Shader-Änderungen in `StereoShaders.metal.txt` und `StereoLayout` (AnatomyCore) gemeinsam halten; die Tests prüfen die Mathematik, CI die Übersetzung.
