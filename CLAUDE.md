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
| 1 | Controller-Diagnose | umgesetzt, wartet auf Abnahme ([Testanleitung](docs/Testanleitung-M1.md)) |
| 2 | Daten-Pipeline | offen |
| 3 | Inspizieren (mono) | offen |
| 4 | Abfragen + Lernen (mono) | offen |
| 5 | Stereo-Modus | offen |
| 6 | Ausbau | offen |

Diese Tabelle nach jeder Abnahme aktualisieren.

## Projektaufbau

- `project.yml` – xcodegen-Spezifikation. Die `.xcodeproj` wird daraus erzeugt und ist nicht im Git.
- `Config/AnatomyXR.xcconfig` – Bundle-ID-Präfix; bindet die lokale, nicht versionierte `Config/Local.xcconfig` ein (Team-ID).
- `AnatomyXR/` – App-Quellen (SwiftUI, iOS 18+, nur iPhone).
  - `App/` – Einstieg und Wurzel-View.
  - `Input/Diagnostics/` – Diagnose-Screen aus Meilenstein 1; `ControllerMonitor` übersetzt GameController-Ereignisse in AnatomyCore-Typen.
- `Packages/AnatomyCore/` – lokales Swift-Package mit der plattformunabhängigen Logik (nur `Foundation`, Swift 6) und deren Tests.
- `docs/` – Plan und Testanleitungen.
- `tools/` – Python-Werkzeuge (ab Meilenstein 2).

## Bauen

```sh
brew install xcodegen          # einmalig
cp Config/Local.xcconfig.example Config/Local.xcconfig   # Team-ID eintragen
xcodegen generate
open AnatomyXR.xcodeproj
```

Tests: `swift test --package-path Packages/AnatomyCore` (macOS oder Linux).

Die App läuft im Swift-5-Modus mit `SWIFT_STRICT_CONCURRENCY=complete`, damit Concurrency-Hinweise nur Warnungen sind. Auf Swift 6 umstellen, sobald sie auf dem Mac warnungsfrei baut.

### Cloud-Sessions ohne Mac

Xcode, iOS-SDK und Simulator fehlen dort. Was geht: eine Swift-Toolchain für Linux von swift.org laden und die AnatomyCore-Tests ausführen. App-Code (SwiftUI, GameController, ARKit) lässt sich dort nicht bauen; dem Nutzer dann klar sagen, was ungeprüft ist.

## Konventionen

- UI-Texte auf Deutsch, Code und Bezeichner auf Englisch.
- Logik ohne UIKit/GameController-Abhängigkeit gehört nach `Packages/AnatomyCore` (nur `Foundation`), damit sie überall testbar bleibt. Die App-Schicht übersetzt nur zwischen Apple-Frameworks und diesen Typen.
- Die Home-/Xbox-Taste nicht belegen (iOS-Systemgesten).
