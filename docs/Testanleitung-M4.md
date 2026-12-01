# Testanleitung Meilenstein 4 – Lernen und Abfragen

**Abnahmekriterium:** Eine komplette Abfrage-Session nur mit dem Controller; der Lernstand bleibt nach einem Neustart erhalten.

Geht in der Hand und in der Brille gleich. Neueste IPA aus GitHub › Actions › **Build** › Artifacts mit Sideloadly installieren.

## Modus-Menü

**Menü** (kurz) öffnet das Menü in der Szene. **Steuerkreuz ↑↓** wählt, **A** öffnet, **B** oder **Menü** schließt.

| Zeile | Wirkung |
| --- | --- |
| Lernen | geführter Durchgang durch die Region |
| Inspizieren | freie Erkundung wie bisher |
| Abfragen | Wiederholung der fälligen Karten (Anzahl steht daneben) |
| Region | **Steuerkreuz ←→** wechselt die Region sofort (Schulter, Arm, Hüfte, Bein, Rumpf) |
| Brillen-Einstellungen | wie in Meilenstein 5 |
| Lernstand & Belegung | Verwaltung am iPhone (siehe Meilenstein 6) |

**Menü lang** stellt das Modell in jedem Modus neu ab.

## Lernen

| Taste | Wirkung |
| --- | --- |
| A | weiter zum nächsten Muskel; der abgeschlossene kommt mit drei Karten ins Abfrage-Deck |
| B | zurück |
| X | aktuellen Muskel isolieren bzw. wieder alle zeigen |
| Y / Y lang | Schicht wechseln / Knochen ein-aus |
| LT / RT | vorherige / nächste Region |
| Steuerkreuz, LB/RB + Steuerkreuz | drehen, zoomen, verschieben |

Der aktuelle Muskel leuchtet, die übrigen sind halbtransparent. Die Karte zeigt Latein, Deutsch, Ursprung, Ansatz, Innervation und Funktion mit Fortschritt (z. B. 3 / 15). Reihenfolge: von oberflächlich nach tief. Bereits gelernte Muskeln werden beim nächsten Start übersprungen.

## Abfragen

Jeder gelernte Muskel hat drei Karten:

- **A – Name:** Ein Muskel leuchtet; wie heißt er?
- **B – Finden:** Der Name steht da; Fadenkreuz auf den Muskel und **A**. Die App prüft selbst und schlägt **Gut** (richtig) oder **Nochmal** (falsch) vor.
- **C – Innervation und Funktion:** Muskel leuchtet mit Namen; Innervation und Funktion nennen.

| Taste | vor dem Aufdecken | nach dem Aufdecken |
| --- | --- | --- |
| A | aufdecken (bei B: anvisierten Muskel bestätigen) | Gut (bei B: vorgeschlagene Bewertung) |
| B | ausgeblendeten Muskel zurückholen | Nochmal (kommt am Ende der Runde wieder) |
| X | anvisierten Muskel ausblenden (für tiefe Muskeln) | Schwer |
| Y | Schicht wechseln | Leicht |

Unter den Bewertungen steht jeweils, wann die Karte wiederkommt (z. B. „1 Min“, „1 T“, „6 T“). Je Runde kommen höchstens 10 neue Karten dazu; fällige Wiederholungen immer.

## Test

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | Modell abstellen, **Menü** › Lernen | Lernkarte zum ersten Muskel der Region, Muskel leuchtet |
| 2 | 3–4 Muskeln mit **A** durchgehen, einmal **B**, einmal **X** | weiter/zurück, Isolieren wirkt |
| 3 | **Menü** › Abfragen | Zahl der fälligen Karten = 3 × durchgegangene Muskeln (max. 10 neue je Runde) |
| 4 | Alle Karten beantworten, dabei jede Bewertung einmal nutzen | „Nochmal“-Karten kommen am Ende wieder; zum Schluss „Fertig für heute“ |
| 5 | Bei einer Finden-Karte bewusst den falschen Muskel anvisieren | „Anvisiert: …“, richtiger Muskel leuchtet, Vorschlag „Nochmal“ |
| 6 | App beenden (wegwischen), neu starten, **Menü** | Fällige Karten wieder 0 bzw. nur die „Nochmal“-Karten; gelernte Muskeln werden im Lernen übersprungen |
| 7 | Region wechseln (Menü › Region ←→ oder im Lernen LT/RT) | anderes Modell am selben Platz; Abfragen zeigt nur Karten dieser Region |

## Rückmeldung

1. Abnahme ja oder nein.
2. Ist das Tempo der Intervalle passend? Die Regeln stehen in `Packages/AnatomyCore/Sources/AnatomyCore/SRS/SM2.swift` und lassen sich leicht ändern.
3. Fehlt eine Information auf Lern- oder Abfragekarte?
