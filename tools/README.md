# Werkzeuge: Daten-Pipeline

Erzeugt aus BodyParts3D 4.0 (CC BY 4.0) die 3D-Assets der App. Die fertigen
Assets liegen eingecheckt unter `AnatomyXR/Resources/Anatomy/`; das Skript wird
nur gebraucht, um sie neu zu erzeugen oder Regionen hinzuzufügen.

```sh
python3 -m venv .venv && .venv/bin/pip install -r tools/requirements.txt
.venv/bin/python tools/import_bp3d.py download          # ~150 MB nach tools/.cache/bp3d
.venv/bin/python tools/import_bp3d.py check             # muscles.json gegen BodyParts3D prüfen
.venv/bin/python tools/import_bp3d.py build schulter    # → AnatomyXR/Resources/Anatomy/schulter.usdz
.venv/bin/python tools/import_bp3d.py build schulter --preview /tmp/vorschau   # + Browser-Vorschau (index.html + glTF)
.venv/bin/python tools/import_bp3d.py inventory         # → tools/bp3d_inventory.tsv
```

## Dateien

| Datei | Inhalt |
| --- | --- |
| `import_bp3d.py` | Download, Prüfung, Export |
| `regions/<region>.json` | Knochen der Region (BodyParts3D-Namen, lateinisch/deutsch), Dreiecksgrenzen, Zieldatei |
| `../AnatomyXR/Resources/Anatomy/muscles.json` | Muskeln mit Inhalten und `meshNodes` (FMA-IDs); welche Muskeln in eine Region kommen, steht dort im Feld `region` |
| `bp3d_inventory.tsv` | alle Muskeln, Knochen und Knorpel in BodyParts3D mit FMA-ID, als Nachschlagewerk für neue Regionen |
| `preview/region_preview.html` | Vorlage der Browser-Vorschau (three.js) |

## Was der Export macht

1. Muskeln (aus `muscles.json`) und Knochen (aus der Regionsdatei) über `isa_element_parts.txt` ihren OBJ-Dateien zuordnen; die IS-A-Hierarchie dient als Plausibilitätsprüfung.
2. Je Konzept ein Mesh: degenerierte Flächen entfernen (in Millimetern, wegen trimeshs absoluter Toleranzen).
3. Durchdringungen trennen: BodyParts3D-Muskeln stecken an Kontaktstellen bis zu einige Millimeter in Nachbarmuskeln und Knochen; die sich schneidenden Flächen flimmern. Muskel-Vertices, die höchstens `separationMaxShift_mm` (1 mm) tief in einem fremden Mesh stecken, werden auf dessen Oberfläche plus `separationGap_mm` (0,3 mm) geschoben. Tiefere Durchdringungen bleiben, weil dünne Muskelplatten sonst umklappen. Knochen bleiben unverändert.
4. Bei Bedarf per Quadric-Decimation auf die Dreiecksgrenze reduzieren, Normalen nach außen richten.
5. mm → m und Achsen drehen: BodyParts3D hat Z oben, −Y vorn; danach gilt Y oben, +Z vorn, rechte Körperseite bei −X.
6. USD schreiben: `/<Region>/Muskeln/<FMA-ID>` und `/<Region>/Knochen/<FMA-ID>`, zwei Materialien. Die Meshes bleiben im gemeinsamen Körper-Koordinatensystem, nur die Wurzel verschiebt die Region in den Ursprung (unten mittig), damit Regionen später zusammenpassen.
7. Als `.usdz` packen und mit allen USD-Validatoren prüfen; jeder `meshNodes`-Eintrag muss als Knoten existieren.

## Regionen

`tools/regions/` enthält Schulter, Arm, Hüfte, Bein und Rumpf (alle rechte Seite, Zwerchfell ganz). Neue Region: Muskeln mit `region` in `muscles.json` eintragen (Mesh-Knoten als FMA-IDs, siehe `bp3d_inventory.tsv`), Regionsdatei mit Knochen, Dreiecksgrenzen und `order` anlegen, `build <region>` ausführen. `build` schreibt dabei auch `bones.json` und `regions.json`.

## Bekannte Lücken in BodyParts3D 4.0

- **Fehlende Muskeln:** M. latissimus dorsi, M. rectus abdominis, M. obliquus internus abdominis, M. transversus abdominis, M. quadratus lumborum (weder im IS-A- noch im Part-of-Baum). Interkostalmuskeln gibt es nur beidseitig als ein Konzept; sie sind deshalb nicht im Rumpf.
- Die IS-A-Einordnung ist uneinheitlich: Teile von M. trapezius, Corpus sterni und Processus xiphoideus hängen nur unter „organ zone“. `check` und `build` melden das als Warnung mit dem englischen Namen; die Zuordnung ist trotzdem richtig.
