# Testanleitung Meilenstein 1 – Controller-Diagnose

**Abnahmekriterium:** Für jede physische Taste des Anki-Controllers ist zu sehen, welches Element ankommt.

## 1. Einmalig einrichten (Mac)

1. Xcode 16 oder neuer, dazu xcodegen: `brew install xcodegen`
2. Repo klonen und Branch `claude/new-session-daq0ef` auschecken.
3. Signierung eintragen:
   ```sh
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```
   In `Config/Local.xcconfig` bei `DEVELOPMENT_TEAM` die Team-ID eintragen (Xcode › Settings › Accounts › Team auswählen; bei kostenloser Apple-ID das „Personal Team“).
4. Projekt erzeugen und öffnen:
   ```sh
   xcodegen generate
   open AnatomyXR.xcodeproj
   ```
5. iPhone per Kabel anschließen, oben als Ziel wählen, **Run** (⌘R).
   - Beim ersten Mal auf dem iPhone: *Einstellungen › Datenschutz & Sicherheit › Entwicklermodus* einschalten und neu starten.
   - Bei kostenloser Apple-ID: *Einstellungen › Allgemein › VPN & Geräteverwaltung* › Entwickler-App vertrauen. Die App läuft nach 7 Tagen ab.

> Diese Session hatte keinen Mac. Die Logik in `Packages/AnatomyCore` ist getestet (18 Tests, unter Linux grün), `ControllerMonitor` wurde gegen einen nachgebauten GameController-Stub typgeprüft. Die SwiftUI-Views und der Xcode-Build selbst sind **ungetestet**. Falls der Build fehlschlägt, schick mir die Fehlermeldungen.

## 2. Controller koppeln

1. Controller in den Kopplungsmodus versetzen. Falls er mehrere Modi hat (z. B. per Tastenkombination beim Einschalten), notieren, welcher Modus aktiv ist.
2. iPhone: *Einstellungen › Bluetooth* › Controller verbinden. Er sollte als „Xbox Wireless Controller“ o. Ä. erscheinen.

## 3. Test

App starten. Oben steht ein großes Feld „Letzte Eingabe“, darunter **Geräte**, **Elemente** und das **Protokoll**.

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | App öffnen, Controller ist gekoppelt | Unter **Geräte** steht der Controller mit Kategorie (z. B. „Xbox One“) und Profilen (z. B. `extendedGamepad`). Darunter ein Abschnitt **Elemente** mit allen Elementen, die der Controller meldet. |
| 2 | Jede physische Taste einzeln **kurz** drücken | Das große Feld zeigt den Elementnamen (z. B. „Button A“) mit „gedrückt“ bzw. „losgelassen nach …“. Die passende Zeile unter **Elemente** ist farbig hinterlegt, ihr Zähler steigt. |
| 3 | Jede Taste einmal **lang** drücken (> 0,5 s) | Im Protokoll steht „losgelassen nach 0,xx s – langer Druck“. |
| 4 | Steuerkreuz und Sticks (falls vorhanden) in alle Richtungen | Protokoll zeigt Richtung, z. B. „Direction Pad: oben“, danach „zurück in Ruhelage“. |
| 5 | Controller aus- und wieder einschalten | Gerät wechselt auf „getrennt“, dann wieder „verbunden“. Zähler bleiben erhalten. |
| 6 | iPhone 2–3 Minuten nicht berühren, nur Controller benutzen | Bildschirm bleibt an (Auto-Sperre ist während der Diagnose aus). |
| 7 | Oben rechts **Bericht** › **Kopieren** oder **Teilen** | Textbericht mit Geräten, benutzten Elementen und Protokoll. |

Elemente mit dem Hinweis **„Systemgeste – nicht belegen“** (z. B. Home-/Xbox-Taste) reserviert iOS. Die App liest sie zur Diagnose trotzdem mit, die Systemfunktion bleibt aber aktiv.

## 4. Ergebnis zurückmelden

Bitte schick mir:

1. den **Bericht** aus Schritt 7 (enthält alles Nötige für die Tastenbelegung),
2. diese Tabelle ausgefüllt, mit einer Zeile je physischer Taste:

| Physische Taste (Beschriftung/Position) | Element laut App | Bemerkung |
| --- | --- | --- |
| z. B. rechte obere Taste | Button A | |
| | | |

3. Bei Abweichungen:
   - **Kein Gerät unter „Geräte“:** Taucht stattdessen „Hardware-Tastatur“ auf, sendet der Controller im Tastaturmodus. Die Tasten erscheinen dann mit HID-Namen, z. B. „Pfeil rechts (HID 0x4F)“. Auch das ist nutzbar, bitte trotzdem melden.
   - **Ändert sich die Lautstärke** oder **springt Musik weiter**, sendet der Controller Medientasten. Die liest die App nicht; dann den Modus am Controller wechseln.
   - **Eine Taste löst gar nichts aus:** bitte notieren, welche.

## Optional: Unit-Tests

```sh
swift test --package-path Packages/AnatomyCore
```
