# Controller-Befund (Meilenstein 1)

Ergebnis der Diagnose vom 30.11.2026 (Bericht vom Nutzer, 109 Protokolleinträge).

## Gerät

- Meldet sich als **Xbox Wireless Controller**, Kategorie „Xbox One“
- Profile: `extendedGamepad`, `microGamepad`
- Akku: wird gemeldet (100 %, voll)

## Tasten, die angekommen sind

| Element (GameController) | Anzeigename iOS | Bemerkung |
| --- | --- | --- |
| Button A | A-Taste | |
| Button B | B-Taste | |
| Button X | X-Taste | |
| Button Y | Y-Taste | |
| Button Menu | Menü-Taste | |
| Button Options | Ansicht-Taste | **iOS meldet eine Systemgeste** auf dieser Taste |
| Direction Pad | Steuerkreuz | digital (±1), kommt als ein Element mit x/y; schnelles Drücken erzeugt kurz Diagonalen |
| Left Shoulder | Linker Bumper | |
| Right Shoulder | Rechter Bumper | |
| Left Trigger | Linker Trigger | als analog gemeldet, sendet aber nur voll gedrückt (digital) |
| Right Trigger | Rechter Trigger | wie links |

Nicht ausgelöst wurden: beide Sticks, Stick-Klicks und die Home-/Xbox-Taste (Systemgeste, wird ohnehin nicht belegt).

Kürzeste gemessene Drücke: 0,12–0,15 s. Ein „langer Druck“ ab 0,5 s ist damit gut unterscheidbar.

## Antworten des Nutzers (30.11.2026)

- **Keine Sticks.** Der Controller hat nur Steuerkreuz und Tasten.
- **Ansicht-Taste löst einen Screenshot aus.** Die Systemgeste ist aktiv.

## Folgen für die Belegung (ab Meilenstein 3)

- Drehen, Zoomen und Verschieben laufen über das Steuerkreuz, z. B. Steuerkreuz = drehen, mit gehaltenem LB = zoomen, mit gehaltenem RB = verschieben.
- „Ansicht“ (Button Options) nicht für App-Aktionen einplanen. Versuch: `preferredSystemGestureState = .disabled`; nur wenn danach zuverlässig kein Screenshot mehr kommt, darf die Taste belegt werden. „Modell neu platzieren“ bekommt standardmäßig eine andere Taste (z. B. Menü lang drücken).
- Trigger sind faktisch digital und können wie normale Tasten belegt werden.
- Verfügbar sind damit sicher: A, B, X, Y, Menü, Steuerkreuz (4 Richtungen), LB, RB, LT, RT, jeweils kurz und lang.
