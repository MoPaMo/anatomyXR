# AnatomyXR

Muskel-Lern-App für iOS (Swift, ARKit, SceneKit): Skelettmuskulatur als 3D-Modell in AR, bedienbar per Gamepad, mit den Modi Lernen, Inspizieren und Abfragen (Spaced Repetition). Nur für den Eigengebrauch.

- Plan: [`docs/Projektplan.md`](docs/Projektplan.md)
- Aktueller Stand: Meilenstein 2 (Daten-Pipeline, Schulter), siehe [`docs/Testanleitung-M2.md`](docs/Testanleitung-M2.md)
- Daten-Pipeline: [`tools/README.md`](tools/README.md)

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

3D-Daten: BodyParts3D, © The Database Center for Life Science, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
