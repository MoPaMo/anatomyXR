# Testanleitung Meilenstein 2 – Daten-Pipeline

**Abnahmekriterium laut Plan:** Das Asset öffnet sich in Xcode/Reality Converter, die Muskeln sind korrekt benannt und ausgerichtet.

Weil Xcode auf deinem Mac nicht läuft, gibt es drei Wege, die zusammen dasselbe abdecken.

## Was geliefert ist

- `AnatomyXR/Resources/Anatomy/schulter.usdz`: rechte Schulter, 2,7 MB, 170.608 Dreiecke (Budget 200.000).
  - **Muskeln:** 15 Muskeln in 21 Mesh-Knoten. Deltoideus, Trapezius und Pectoralis major bestehen aus je drei Teilen.
  - **Referenzschicht:** 41 Knochen und Knorpel: Scapula, Clavicula, Humerus, Sternum, Rippen 1–9 mit Rippenknorpeln, C1–Th12.
  - **Ausrichtung:** Y oben, Vorderseite nach +Z, steht auf y = 0.
  - **Knoten:** benannt nach FMA-ID, z. B. `/Schulter/Muskeln/FMA34680`.
- `AnatomyXR/Resources/Anatomy/muscles.json`: die 15 Schultermuskeln mit Latein, Deutsch, Schicht, Ursprung, Ansatz, Innervation, Funktion und `meshNodes`. Alles von mir vorbefüllt, alles `verified: false`.
- `tools/import_bp3d.py`: das Import-Skript (Anleitung in `tools/README.md`).

## 1. Prüfung durch Apple (automatisch im CI)

Im Lauf des Workflows **Build** (GitHub › Actions) muss der Schritt **„Anatomie-Assets mit SceneKit prüfen“** grün sein. Dort lädt Apples SceneKit das USDZ genau so, wie es die App später tut. Geprüft wird:
- ob jeder `meshNodes`-Eintrag als Knoten mit Geometrie existiert,
- ob Y die Höhe ist,
- ob die Region auf y = 0 steht.

## 2. Sichtprüfung in der Browser-Vorschau

Die Vorschau stammt aus derselben Pipeline mit denselben Knotennamen wie das USDZ.

| # | Schritt | Erwartung |
| --- | --- | --- |
| 1 | Ansicht **Vorne** | Rechte Schulter links im Bild, Brustbein und Wirbelsäule rechts. Deltamuskel außen auf der Schulter, Pectoralis major auf der Brust. |
| 2 | Ansicht **Hinten** | Wirbelsäule links im Bild, Trapezius vom Hinterkopf bis Th12, Humerus rechts. |
| 3 | Ansicht **Rechts** | Blick auf die rechte Körperseite: Brust rechts, Rücken links im Bild, Zacken des Serratus anterior auf den Rippen. |
| 4 | Jeden Muskel in der Liste antippen | Der Muskel leuchtet gold im Modell. Form und Lage passen zum Namen. Mit **Nur Auswahl** freistellen, mit den Schicht-Schaltern tiefere Muskeln freilegen. |
| 5 | Im Modell auf Muskeln oder Knochen tippen | Name und FMA-ID erscheinen rechts. Mit der Maus zeigt ein Tooltip auch den Teil, z. B. „clavicular part of right deltoid“. |
| 6 | Inhalte rechts lesen (optional) | Ursprung, Ansatz, Innervation und Funktion mit deinem Lehrbuch vergleichen. |

## 3. Echtes USDZ auf dem iPhone (AR Quick Look)

1. Auf GitHub `AnatomyXR/Resources/Anatomy/schulter.usdz` öffnen › **Download raw file** › in **Dateien** sichern.
2. In der Dateien-App antippen. Es öffnet sich die 3D-Vorschau, oben lässt sich auf **AR** umschalten.
3. Erwartung: aufrecht stehend, etwa 29 × 48 × 24 cm, Muskeln rot, Knochen elfenbeinfarben.

Falls du doch Reality Converter oder Xcode öffnen kannst: In der Szenenhierarchie steht `Schulter › Muskeln › FMA…` und `Schulter › Knochen › FMA…`.

## Bekannte Lücken

- **M. latissimus dorsi fehlt.** BodyParts3D 4.0 enthält ihn nicht, weder im IS-A- noch im Part-of-Baum.
- Nur die **rechte Seite** ist enthalten. Paarige Muskeln heißen `…-dexter`, damit später `…-sinister` dazukommen kann.
- Die Schichtzuordnung (1 oberflächlich bis 3 tief) ist meine Einteilung und gehört mit zur Prüfung.

## Rückmeldung

1. Abnahme ja oder nein; falls nein, welcher Muskel falsch benannt, platziert oder gedreht ist.
2. Korrekturen an den Inhalten. Geprüfte Muskeln kannst du mir nennen („Deltoideus geprüft“), dann setze ich `verified: true`, oder du änderst `muscles.json` selbst.
3. Latissimus dorsi: weglassen oder später aus einer anderen Quelle ergänzen? Infrage käme das Open 3D Model von anatomytool.org (CC BY-SA).
