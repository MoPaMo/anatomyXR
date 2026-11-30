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

## Folgen für die Belegung (ab Meilenstein 3)

- Hat der Controller keine Sticks (offen, siehe unten), müssen Drehen, Zoomen und Verschieben über das Steuerkreuz laufen, z. B. Steuerkreuz = drehen, mit gehaltenem LB = zoomen, mit gehaltenem RB = verschieben.
- „Ansicht“ (Button Options) ist von iOS für eine Systemgeste belegt. Vor der Nutzung in der App `preferredSystemGestureState = .disabled` setzen und prüfen, ob die Taste dann zuverlässig nur in der App wirkt; sonst eine andere Taste für „Modell neu platzieren“ nehmen.
- Trigger sind faktisch digital und können wie normale Tasten belegt werden.

## Offene Fragen an den Nutzer

- Hat der Controller Sticks, die im Test nur nicht benutzt wurden?
- Ist beim Drücken der Ansicht-Taste auf dem iPhone etwas passiert (z. B. Screenshot, Aufnahme)?
