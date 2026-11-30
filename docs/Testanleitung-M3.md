# Testanleitung Meilenstein 3 – Inspizieren (mono)

**Abnahmekriterium:** Ich kann jeden Schultermuskel mit dem Controller anvisieren und benennen lassen.

Getestet wird mit dem iPhone in der Hand, noch ohne Brille. Der Stereo-Modus für die Brille ist der nächste Meilenstein.

## Installieren

Neueste IPA aus GitHub › Actions › **Build** › Artifacts, mit Sideloadly installieren wie in Meilenstein 1. Beim ersten Start fragt iOS nach der Kamera: **Erlauben** (ARKit braucht sie).

## Tastenbelegung

| Taste | kurz | lang (über 0,5 s) |
| --- | --- | --- |
| A | Modell abstellen; danach Detailkarte zum Muskel öffnen/schließen | – |
| B | zurück: Karte schließen › Isolieren beenden › zuletzt ausgeblendeten Muskel zurückholen | – |
| X | anvisierten Muskel ausblenden | Muskel isolieren bzw. Isolieren beenden |
| Y | Schichten durchschalten: alle › ab Schicht 2 › nur Schicht 3 | Knochen ein/aus |
| Steuerkreuz (halten) | links/rechts drehen, hoch/runter neigen | – |
| LB + Steuerkreuz hoch/runter | vergrößern/verkleinern | – |
| RB + Steuerkreuz | verschieben (relativ zur Blickrichtung) | – |
| LT / RT | vorheriger/nächster Muskel, ohne zu zielen | – |
| Menü | zur Controller-Diagnose und zurück | Modell neu platzieren |
| Ansicht | nicht belegt (löst den iOS-Screenshot aus) | – |

Jede erkannte Aktion gibt eine kurze Vibration und einen Klick (Klick nur, wenn das iPhone nicht stumm ist). Geht eine Aktion gerade nicht, z. B. A ohne anvisierten Muskel, kommt eine Fehler-Vibration.

## Test

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | App starten, iPhone auf einen Tisch richten und langsam bewegen | Oben steht „Tischfläche anvisieren …“. Sobald eine Fläche erkannt ist, folgt ein halbtransparentes Modell dem Fadenkreuz, Vorderseite zu dir. |
| 2 | **A** drücken (oder auf den Bildschirm tippen) | Das Modell steht fest auf dem Tisch, etwa 48 cm hoch. Für ein paar Sekunden erscheint ein Hinweis zur Steuerung. |
| 3 | Fadenkreuz auf einen Muskel richten | Das Fadenkreuz wird gold, der Muskel leuchtet gold. Darunter steht ein Label mit Latein, Deutsch und „Inhalte unbestätigt“. Auf Knochen erscheint deren Name mit „Knochen“. |
| 4 | **A** auf einem Muskel | Detailkarte mit Ursprung, Ansatz, Innervation und Funktion. Solange sie offen ist, wechselt sie beim Umsehen nicht. **B** schließt sie. |
| 5 | Steuerkreuz halten, dann mit **LB** und mit **RB** | Modell dreht/neigt sich, wird größer/kleiner, verschiebt sich auf dem Tisch. |
| 6 | **Y** mehrmals | Oben wechselt „alle Schichten“ › „ab Schicht 2“ › „nur Schicht 3“. Oberflächliche Muskeln verschwinden. **Y lang** blendet die Knochen aus und wieder ein. |
| 7 | Muskel anvisieren, **X** | Muskel verschwindet. **B** holt ihn zurück. |
| 8 | Muskel anvisieren, **X lang** | Nur dieser Muskel bleibt sichtbar (plus Knochen). **B** oder **X lang** beendet das. |
| 9 | **LT** / **RT** | Die Auswahl springt durch die sichtbaren Muskeln, das Label wechselt. |
| 10 | **Menü** kurz, dann noch mal | Diagnose-Screen, dann zurück zum Modell, das noch am selben Platz steht. |
| 11 | **Menü lang** | Modell folgt wieder dem Fadenkreuz und lässt sich neu abstellen. |
| 12 | 2–3 Minuten nur den Controller benutzen | Bildschirm bleibt an. |

## Abnahme-Checkliste: alle 15 Muskeln anvisieren

Tiefe Muskeln erreichst du mit **Y** (Schichten), **X** (ausblenden) oder **LT/RT**.

- [ ] M. trapezius
- [ ] M. deltoideus
- [ ] M. pectoralis major
- [ ] M. levator scapulae
- [ ] M. rhomboideus minor
- [ ] M. rhomboideus major
- [ ] M. serratus anterior
- [ ] M. pectoralis minor
- [ ] M. subclavius
- [ ] M. supraspinatus
- [ ] M. infraspinatus
- [ ] M. teres minor
- [ ] M. teres major
- [ ] M. subscapularis
- [ ] M. coracobrachialis

## Bekannte Grenzen

- Der anvisierte Muskel **leuchtet** gold, statt umrandet zu sein. Ein echter Umriss braucht einen eigenen Render-Pass. Den baue ich lieber im Stereo-Modus, weil das Rendern dort ohnehin neu aufgesetzt wird.
- Größe und Position von Label, Karte und Status sind für das iPhone in der Hand gewählt; in der Brille werden sie im nächsten Meilenstein angepasst.
- Das Modell ist nur über seine Position verankert. Bei schnellen Bewegungen oder schlechtem Licht kann es leicht wandern; dann mit **Menü lang** neu abstellen.

## Rückmeldung

1. Abnahme ja oder nein, mit der abgehakten Liste.
2. Fühlt sich die Steuerung richtig an? Drehrichtung, Tempo, die Belegung von LB/RB und das Neigen.
3. Sind Label und Karte gut lesbar (Größe, Position)?
