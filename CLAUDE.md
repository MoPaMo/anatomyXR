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
| 1 | Controller-Diagnose | in Arbeit |
| 2 | Daten-Pipeline | offen |
| 3 | Inspizieren (mono) | offen |
| 4 | Abfragen + Lernen (mono) | offen |
| 5 | Stereo-Modus | offen |
| 6 | Ausbau | offen |

Diese Tabelle nach jeder Abnahme aktualisieren.

## Projektaufbau

- `project.yml` – xcodegen-Spezifikation. Die `.xcodeproj` wird daraus erzeugt und ist nicht im Git.
- `Config/AnatomyXR.xcconfig` – Bundle-ID-Präfix; bindet die lokale, nicht versionierte `Config/Local.xcconfig` ein (Team-ID).
- `AnatomyXR/` – App-Quellen (SwiftUI, Swift 6, iOS 18+).
  - `App/` – Einstieg und Wurzel-View.
  - `Input/` – Controller-Eingaben. `Diagnostics/` ist der Diagnose-Screen aus Meilenstein 1.
- `AnatomyXRTests/` – Unit-Tests für die plattformunabhängige Logik.
- `docs/` – Plan und Testanleitungen.
- `tools/` – Python-Werkzeuge (ab Meilenstein 2).

## Bauen

```sh
brew install xcodegen          # einmalig
cp Config/Local.xcconfig.example Config/Local.xcconfig   # Team-ID eintragen
xcodegen generate
open AnatomyXR.xcodeproj
```

Tests: `xcodebuild test -project AnatomyXR.xcodeproj -scheme AnatomyXR -destination 'platform=iOS Simulator,name=iPhone 16'`

## Konventionen

- UI-Texte auf Deutsch, Code und Bezeichner auf Englisch.
- Logik ohne UIKit/GameController-Abhängigkeit in eigene Dateien (nur `Foundation`), damit sie testbar bleibt.
- Die Home-/Xbox-Taste nicht belegen (iOS-Systemgesten).
