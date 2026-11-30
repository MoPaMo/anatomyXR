# Testanleitung Meilenstein 5 – Stereo-Modus (Brille)

**Abnahmekriterium:** 10 Minuten in der Brille ohne Ruckeln, die Muskeln wirken räumlich.

Headset: Gear VR mit iPhone (6,1–6,3″), Rückkamera frei. Bedienung nur mit dem Controller; das Touchpad der Gear VR funktioniert mit dem iPhone nicht.

## Vorbereiten

1. Neueste IPA aus GitHub › Actions › **Build** › Artifacts mit Sideloadly installieren.
2. **Ausrichtungssperre aus** (Kontrollzentrum). Sonst bleibt die App im Hochformat, und die zwei Bilder stimmen nicht.
3. App starten, Modell wie bisher mit dem iPhone in der Hand auf den Tisch stellen (Fadenkreuz auf die Fläche, **A**).
4. Auf **Brille** umschalten, entweder
   - oben rechts auf das Brillen-Symbol tippen oder
   - **Menü** › Brillen-Einstellungen › Zeile „Anzeige“ › **A** (zeigt „Brille“).
5. iPhone ins Querformat drehen und in die Gear VR setzen. Beide Querformat-Richtungen funktionieren, die App folgt der Lage.

## Kalibrieren (einmalig, wird gespeichert)

**Menü** öffnet die Brillen-Einstellungen direkt in der Brille. **Steuerkreuz hoch/runter** wählt eine Zeile, **links/rechts** ändert den Wert, **A** schaltet Ein/Aus-Zeilen um, **Y lang** setzt alles auf Standard zurück. **B** schließt die Einstellungen, **Menü** führt weiter zur Diagnose.

| Zeile | Wozu | So einstellen |
| --- | --- | --- |
| Testgitter | Hilfsgitter mit goldenem Mittelpunkt | auf **an** stellen, nach dem Kalibrieren wieder **aus** |
| Linsenabstand | Bildmitten unter die Linsen | bis die beiden Gitter mühelos zu einem verschmelzen und der Punkt mittig sitzt |
| Linsenhöhe | Bildmitte senkrecht | falls der goldene Punkt über oder unter der Linsenmitte sitzt |
| Verzerrung k1, k2 | gerade Linien | Linien nach außen gewölbt (Kissen) › Werte erhöhen; nach innen gewölbt (Tonne) › verringern. Erst k1, dann k2 fein |
| Sichtfeld | natürliche Größe | Kopf drehen: Die Welt soll fest stehen, nicht mitschwimmen oder zurückbleiben |
| Augenabstand | Tiefe | Standard 64 mm; dein eigener Augenabstand, falls bekannt |
| Hintergrund | Kamerabild oder VR-Raum | was angenehmer ist |
| Kamerabild | echte Größe oder bildfüllend | „echte Größe“: Kamerafenster in der Mitte, Bewegung 1:1. „Bildfüllend“: größer, aber die Welt bewegt sich schneller als der Kopf (kann übel machen) |
| Text-Abstand | Abstand von Fadenkreuz und Texten | so, dass Texte scharf und bequem lesbar sind |

## Test

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | In der Brille geradeaus schauen | Links und rechts je ein Bild, im Kopf verschmolzen zu einem. Fadenkreuz in der Mitte, Statuszeile oben. |
| 2 | Zum Modell schauen und den Kopf bewegen | Das Modell bleibt fest auf dem Tisch stehen und wirkt räumlich. Näher liegende Muskeln stehen sichtbar vor tieferen. |
| 3 | Kopf so drehen, dass das Fadenkreuz auf einem Muskel liegt | Muskel leuchtet gold, Label erscheint. Bedienung wie in Meilenstein 3 (A Karte, X ausblenden, Y Schichten …). |
| 4 | Steuerkreuz, LB/RB + Steuerkreuz | Drehen, zoomen, verschieben wie bisher |
| 5 | Muskeln an Kontaktstellen genau ansehen | Kein Flimmern mehr, und jeder Muskel hat seine eigene Farbe (siehe unten) |
| 6 | 10 Minuten am Stück benutzen | Kein Ruckeln, keine Übelkeit, Bildschirm bleibt an |
| 7 | Zurück zur Hand-Ansicht | **Menü** › Anzeige › **A** (zeigt „Hand“) oder lange auf den Bildschirm tippen |

## Auch neu in diesem Build

Beides geht auf deine Rückmeldung zu Meilenstein 3 zurück:

- **Eigene Farbe je Muskel.** Zwölf warme Töne; benachbarte Muskeln unterscheiden sich.
- **Weniger Flimmern.**
  - Muskeln, die bis 1 mm in Nachbarmuskeln oder Knochen steckten, sind jetzt 0,3 mm davon getrennt.
  - In der Brille ist die Tiefenauflösung höher (nächste Ebene 5 cm statt 1 mm).
  - Tiefere Überschneidungen aus den BodyParts3D-Daten bleiben als klare Kanten sichtbar.

## Bekannte Grenzen

- Die Linsenwerte der Gear VR für ein iPhone sind Schätzungen. Deshalb gibt es die Kalibrierung, und deine Werte mache ich danach zum Standard.
- Noch keine Kantenglättung in der Brille; Muskelränder können treppig wirken.
- Das Kamerabild ist mono, nur das Modell ist stereoskopisch (wie im Plan vorgesehen).
- Die Diagnose-Seite ist eine normale Bildschirmseite und in der Brille nicht lesbar. **Menü** führt von dort zurück zum Modell.

## Rückmeldung

1. Abnahme ja oder nein: 10 Minuten ruckelfrei? Räumlich? Bequem?
2. Deine kalibrierten Werte (die Zeilen der Einstellungen abschreiben). Ich übernehme sie als Standard für Gear VR + iPhone.
3. Welcher Hintergrund und welche Kamerabild-Größe angenehmer ist.
4. Ist das Flimmern an den Kontaktstellen weg oder deutlich weniger?
