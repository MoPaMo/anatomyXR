# Testanleitung Meilenstein 1 – Controller-Diagnose

**Abnahmekriterium:** Für jede physische Taste des Anki-Controllers ist zu sehen, welches Element ankommt.

## 1. App aufs iPhone bringen

### Weg A: fertige IPA von GitHub (ohne Xcode)

GitHub baut die App bei jeder Code-Änderung automatisch (Workflow „Build“).

1. **Sideloadly** installieren (sideloadly.io, für macOS und Windows). Open-Source-Alternative: **AltStore** mit AltServer.
2. Auf GitHub im Repo › **Actions** › **Build** › den neuesten Lauf mit grünem Haken öffnen. Unten unter **Artifacts** `AnatomyXR-<Nummer>` herunterladen (dafür bei GitHub angemeldet sein) und die ZIP entpacken. Darin liegt `AnatomyXR.ipa`.
3. iPhone per USB an den Mac, Sideloadly öffnen, die `.ipa` hineinziehen, Apple-ID eintragen, **Start**.
   - Sideloadly ist ein Drittanbieter-Tool und bekommt dein Apple-ID-Passwort. Wer das nicht möchte, legt dafür eine zweite, kostenlose Apple-ID an.
4. Auf dem iPhone:
   - *Einstellungen › Allgemein › VPN & Geräteverwaltung* › deine Apple-ID › **Vertrauen**.
   - *Einstellungen › Datenschutz & Sicherheit › Entwicklermodus* einschalten, iPhone neu starten.
5. Mit kostenloser Apple-ID läuft die App nach 7 Tagen ab; dann Schritt 3 wiederholen.

### Weg B: selbst bauen mit Xcode

Braucht Xcode 16 oder neuer, also mindestens macOS 14.5.

1. `brew install xcodegen`, Repo klonen, Branch `claude/new-session-daq0ef` auschecken.
2. `cp Config/Local.xcconfig.example Config/Local.xcconfig` und dort bei `DEVELOPMENT_TEAM` die Team-ID eintragen (Xcode › Settings › Accounts; bei kostenloser Apple-ID das „Personal Team“).
3. `xcodegen generate`, dann `open AnatomyXR.xcodeproj`.
4. iPhone per Kabel anschließen, als Ziel wählen, **Run** (⌘R). Entwicklermodus und Vertrauen wie in Weg A, Schritt 4.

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
