# AnatomyXR

Muskel-Lern-App für iOS (Swift, ARKit, SceneKit): Skelettmuskulatur als 3D-Modell in AR, bedienbar per Gamepad, mit den Modi Lernen, Inspizieren und Abfragen (Spaced Repetition). Nur für den Eigengebrauch.

- Plan: [`docs/Projektplan.md`](docs/Projektplan.md)
- Aktueller Stand: Meilenstein 1 (Controller-Diagnose), siehe [`docs/Testanleitung-M1.md`](docs/Testanleitung-M1.md)

## Bauen

Ohne eigenes Xcode: GitHub Actions baut bei jeder Code-Änderung eine unsignierte `AnatomyXR.ipa` (Actions › Build › Artifacts), installierbar mit Sideloadly oder AltStore. Details in der Testanleitung.

Mit Xcode 16+:

```sh
brew install xcodegen
cp Config/Local.xcconfig.example Config/Local.xcconfig   # Team-ID eintragen
xcodegen generate
open AnatomyXR.xcodeproj
```

Unit-Tests der plattformunabhängigen Logik (macOS oder Linux):

```sh
swift test --package-path Packages/AnatomyCore
```

## Lizenzen

3D-Daten (ab Meilenstein 2): BodyParts3D, © The Database Center for Life Science, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
