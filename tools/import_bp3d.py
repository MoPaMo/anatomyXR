#!/usr/bin/env python3
"""Daten-Pipeline: BodyParts3D 4.0 → USDZ je Körperregion.

Befehle (aus dem Repo-Wurzelverzeichnis):

    python tools/import_bp3d.py download          # Rohdaten in tools/.cache/bp3d laden
    python tools/import_bp3d.py inventory         # alle Muskeln/Knochen → tools/bp3d_inventory.tsv
    python tools/import_bp3d.py check             # muscles.json gegen BodyParts3D prüfen
    python tools/import_bp3d.py build schulter    # Region als USDZ exportieren

Quelle: BodyParts3D 4.0, © The Database Center for Life Science, CC BY 4.0
https://dbarchive.biosciencedbc.jp/en/bodyparts3d/download.html

Koordinaten: BodyParts3D liefert Millimeter mit Z nach oben, −Y nach vorn
(anterior) und der rechten Körperseite bei −X. SceneKit/USD erwarten Meter
und Y nach oben. Die Pipeline skaliert um 0,001 und dreht um −90° um X:
(x, y, z) → (x, z, −y). Danach zeigt die Vorderseite nach +Z, die rechte
Körperseite bleibt bei −X (keine Spiegelung).
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import sys
import urllib.request
import zipfile
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parent.parent
DEFAULT_CACHE = REPO / "tools" / ".cache" / "bp3d"
MUSCLES_JSON = REPO / "AnatomyXR" / "Resources" / "Anatomy" / "muscles.json"
BONES_JSON = REPO / "AnatomyXR" / "Resources" / "Anatomy" / "bones.json"
REGIONS_JSON = REPO / "AnatomyXR" / "Resources" / "Anatomy" / "regions.json"
REGIONS_DIR = REPO / "tools" / "regions"
INVENTORY = REPO / "tools" / "bp3d_inventory.tsv"

BASE_URL = "https://dbarchive.biosciencedbc.jp/data/bodyparts3d/LATEST/"
OBJ_ZIP = "isa_BP3D_4.0_obj_99.zip"
OBJ_DIR = "isa_BP3D_4.0_obj_99"
META_FILES = ["isa_parts_list_e.txt", "isa_inclusion_relation_list.txt", "isa_element_parts.txt"]

ATTRIBUTION = "BodyParts3D 4.0, (c) The Database Center for Life Science, CC BY 4.0"

# Oberbegriffe der IS-A-Hierarchie. BodyParts3D ordnet Muskelteile nicht
# einheitlich ein (z. B. Trapezius-Teile nur als „organ zone“), deshalb
# mehrere Wurzeln; nicht erkannte Teile meldet `check` als Warnung.
MUSCLE_ROOTS = {"muscle organ", "zone of muscle organ", "head of muscle organ"}
BONE_ROOTS = {"bone organ", "zone of bone organ"}
CARTILAGE_ROOTS = {"cartilage organ", "cartilage organ component"}

# Rotation BodyParts3D → SceneKit: (x, y, z) → (x, z, −y)
ROTATION = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], dtype=np.float64)
MM_TO_M = 0.001

MUSCLE_COLOR = (0.69, 0.23, 0.21)
BONE_COLOR = (0.89, 0.85, 0.76)


# ---------------------------------------------------------------------------
# BodyParts3D-Daten


class BP3D:
    """Zugriff auf Metadaten und OBJ-Dateien im Cache-Verzeichnis."""

    def __init__(self, cache: Path):
        missing = [f for f in [*META_FILES, OBJ_ZIP] if not (cache / f).exists()]
        if missing:
            sys.exit(f"Fehlende Dateien in {cache}: {', '.join(missing)}\n"
                     f"Zuerst ausführen: python tools/import_bp3d.py download")
        self.names: dict[str, str] = {}
        for row in self._rows(cache / "isa_parts_list_e.txt"):
            self.names[row[0]] = row[2]
        self.by_name = {name: cid for cid, name in self.names.items()}
        self.parents: dict[str, list[str]] = defaultdict(list)
        for parent, _, child, _ in self._rows(cache / "isa_inclusion_relation_list.txt"):
            self.parents[child].append(parent)
        self.elements: dict[str, list[str]] = defaultdict(list)
        for cid, _, element in self._rows(cache / "isa_element_parts.txt"):
            self.elements[cid].append(element)
        self.archive = zipfile.ZipFile(cache / OBJ_ZIP)

    @staticmethod
    def _rows(path: Path):
        with path.open(encoding="utf-8", newline="") as handle:
            reader = csv.reader(handle, delimiter="\t")
            next(reader)  # Kopfzeile
            for row in reader:
                if row:
                    yield row

    def ancestors(self, cid: str) -> list[str]:
        seen: list[str] = []
        stack = [cid]
        while stack:
            for parent in self.parents[stack.pop()]:
                if parent not in seen:
                    seen.append(parent)
                    stack.append(parent)
        return seen

    def kind(self, cid: str) -> str:
        names = {self.names.get(a, "") for a in self.ancestors(cid)}
        if names & MUSCLE_ROOTS:
            return "muscle"
        if names & BONE_ROOTS:
            return "bone"
        if names & CARTILAGE_ROOTS:
            return "cartilage"
        return "other"

    def resolve(self, bp3d_name: str) -> str:
        if bp3d_name not in self.by_name:
            sys.exit(f"BodyParts3D kennt „{bp3d_name}“ nicht.")
        return self.by_name[bp3d_name]

    def load_mesh(self, cid: str):
        """Alle Element-Dateien eines Konzepts zu einem Mesh vereinen (BP3D-Koordinaten)."""
        import trimesh

        files = self.elements.get(cid)
        if not files:
            sys.exit(f"{cid} ({self.names.get(cid, '?')}) hat keine Mesh-Dateien.")
        parts = [parse_obj(self.archive.read(f"{OBJ_DIR}/{fj}.obj")) for fj in files]
        vertices = np.concatenate([p[0] for p in parts])
        offsets = np.cumsum([0] + [len(p[0]) for p in parts[:-1]])
        faces = np.concatenate([p[1] + o for p, o in zip(parts, offsets)])
        return trimesh.Trimesh(vertices=vertices, faces=faces, process=True)


def parse_obj(data: bytes) -> tuple[np.ndarray, np.ndarray]:
    """Minimaler OBJ-Leser: nur Vertices und (triangulierte) Flächen."""
    vertices: list[list[float]] = []
    faces: list[list[int]] = []
    for raw in data.decode("utf-8", "replace").splitlines():
        parts = raw.split()
        if not parts:
            continue
        if parts[0] == "v":
            vertices.append([float(c) for c in parts[1:4]])
        elif parts[0] == "f":
            idx = []
            for token in parts[1:]:
                i = int(token.split("/")[0])
                idx.append(i - 1 if i > 0 else len(vertices) + i)
            for k in range(1, len(idx) - 1):  # Fächer-Triangulierung
                faces.append([idx[0], idx[k], idx[k + 1]])
    return np.asarray(vertices, dtype=np.float64), np.asarray(faces, dtype=np.int64)


# ---------------------------------------------------------------------------
# Befehle


def cmd_download(args) -> None:
    cache: Path = args.cache
    cache.mkdir(parents=True, exist_ok=True)
    for name in [*META_FILES, OBJ_ZIP]:
        target = cache / name
        if target.exists() and not args.force:
            print(f"vorhanden: {target.relative_to(REPO) if target.is_relative_to(REPO) else target}")
            continue
        print(f"lade {name} …", flush=True)
        tmp = target.with_suffix(target.suffix + ".part")
        with urllib.request.urlopen(BASE_URL + name) as response, tmp.open("wb") as out:
            while chunk := response.read(1 << 20):
                out.write(chunk)
        tmp.rename(target)
    with zipfile.ZipFile(cache / OBJ_ZIP) as archive:
        count = sum(1 for n in archive.namelist() if n.endswith(".obj"))
    print(f"fertig: {count} OBJ-Dateien")


def cmd_inventory(args) -> None:
    bp = BP3D(args.cache)
    rows = []
    for cid, name in bp.names.items():
        kind = bp.kind(cid)
        if kind in ("muscle", "bone", "cartilage") and bp.elements.get(cid):
            parents = ", ".join(bp.names[p] for p in bp.parents[cid])
            rows.append((kind, name, cid, " ".join(bp.elements[cid]), parents))
    rows.sort()
    with INVENTORY.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, delimiter="\t", lineterminator="\n")
        writer.writerow(["kind", "bp3d_name", "fma_id", "element_files", "isa_parents"])
        writer.writerows(rows)
    counts = defaultdict(int)
    for row in rows:
        counts[row[0]] += 1
    print(f"{INVENTORY.relative_to(REPO)}: " + ", ".join(f"{k}: {v}" for k, v in sorted(counts.items())))


def load_muscles() -> list[dict]:
    return json.loads(MUSCLES_JSON.read_text(encoding="utf-8"))["muscles"]


REQUIRED_FIELDS = {
    "id": str, "latin": str, "german": str, "region": str, "layer": int,
    "origin": str, "insertion": str, "innervation": str, "action": str,
    "meshNodes": list, "verified": bool,
}


def validate_muscles(bp: BP3D | None, muscles: list[dict]) -> tuple[list[str], list[str]]:
    """Prüft Schema und (mit BP3D) die Mesh-Knoten. Gibt (Fehler, Warnungen) zurück."""
    errors: list[str] = []
    warnings: list[str] = []
    seen_ids: set[str] = set()
    seen_nodes: dict[str, str] = {}
    for m in muscles:
        mid = m.get("id", "?")
        for key, typ in REQUIRED_FIELDS.items():
            if not isinstance(m.get(key), typ) or (typ is str and not m[key].strip()):
                errors.append(f"{mid}: Feld „{key}“ fehlt oder hat falschen Typ")
        if mid in seen_ids:
            errors.append(f"{mid}: doppelte id")
        seen_ids.add(mid)
        for node in m.get("meshNodes", []):
            if node in seen_nodes:
                errors.append(f"{mid}: Mesh-Knoten {node} gehört schon zu {seen_nodes[node]}")
            seen_nodes[node] = mid
            if bp is None:
                continue
            if node not in bp.names:
                errors.append(f"{mid}: {node} gibt es in BodyParts3D nicht")
            elif not bp.elements.get(node):
                errors.append(f"{mid}: {node} ({bp.names[node]}) hat keine Mesh-Dateien")
            elif bp.kind(node) != "muscle":
                warnings.append(f"{mid}: {node} ({bp.names[node]}) ist laut IS-A-Hierarchie "
                                f"kein Muskel, sondern „{bp.kind(node)}“ – bitte Namen prüfen")
    return errors, warnings


def cmd_check(args) -> None:
    bp = BP3D(args.cache)
    muscles = load_muscles()
    errors, warnings = validate_muscles(bp, muscles)
    for m in muscles:
        nodes = ", ".join(f"{n} = {bp.names.get(n, '?')}" for n in m["meshNodes"])
        flag = "" if m["verified"] else "  [unbestätigt]"
        print(f"{m['region']:10} L{m['layer']} {m['latin']:28} {nodes}{flag}")
    report(errors, warnings)


def report(errors: list[str], warnings: list[str]) -> None:
    for w in warnings:
        print(f"WARNUNG: {w}")
    for e in errors:
        print(f"FEHLER: {e}")
    if errors:
        sys.exit(1)


# ---------------------------------------------------------------------------
# Build


@dataclass
class Part:
    fma: str
    bp3d_name: str
    group: str  # "Muskeln" oder "Knochen"
    mesh: object = field(repr=False)
    cap: int = 0
    original_faces: int = 0
    # Muskel-id bzw. FMA-ID des Knochens; Teile desselben Muskels trennen wir nicht.
    owner: str = ""


def boundary_edges(mesh) -> int:
    """Kanten mit nur einer angrenzenden Fläche, also sichtbare Löcher."""
    import trimesh

    return len(trimesh.grouping.group_rows(mesh.edges_sorted, require_count=1))


def to_scenekit(mesh) -> None:
    """mm → m und Achsen BodyParts3D → SceneKit, in-place."""
    mesh.vertices = (mesh.vertices @ ROTATION.T) * MM_TO_M


def points_inside(mesh, vertices: np.ndarray, candidates: np.ndarray, chunk: int = 1000):
    """Welche Kandidaten liegen innerhalb von `mesh`? Entscheidet über den
    nächsten Oberflächenpunkt und dessen Flächennormale (nach außen) – braucht
    viel weniger Speicher als trimeshs Strahltest. Gibt Indizes, nächste Punkte
    und Dreiecke der innen liegenden Vertices zurück."""
    import trimesh

    found, closest_points, closest_triangles = [], [], []
    for start in range(0, len(candidates), chunk):
        index = candidates[start:start + chunk]
        points = vertices[index]
        closest, _, triangles = trimesh.proximity.closest_point(mesh, points)
        inside = ((points - closest) * mesh.face_normals[triangles]).sum(axis=1) < 0
        found.append(index[inside])
        closest_points.append(closest[inside])
        closest_triangles.append(triangles[inside])
    return np.concatenate(found), np.concatenate(closest_points), np.concatenate(closest_triangles)


def separate_overlaps(parts: list["Part"], gap_mm: float, max_shift_mm: float, iterations: int = 2) -> int:
    """Muskeln aus anderen Muskeln und Knochen herausschieben.

    BodyParts3D-Muskeln durchdringen sich an Kontaktstellen um bis zu einige
    Millimeter; die sich schneidenden Flächen flimmern beim Betrachten. Jeder
    Muskel-Vertex, der in einem fremden Mesh steckt, wird auf dessen Oberfläche
    plus `gap_mm` nach außen gesetzt, aber nur wenn er dafür höchstens
    `max_shift_mm` wandern muss: Tiefere Durchdringungen sind keine flimmernden
    Kontaktflächen, und dünne Muskelplatten (Trapezius, Rhomboidei) würden beim
    weiten Verschieben umklappen und Löcher zeigen. Knochen bleiben unverändert.
    Läuft auf den unreduzierten Original-Meshes (in mm), vor der Polygonreduktion.

    Returns: Anzahl verschobener Vertices."""
    from scipy.spatial import cKDTree

    moved_total = 0
    for _ in range(iterations):
        moved = 0
        for a in parts:
            if a.group != "Muskeln":
                continue
            for b in parts:
                if b is a or b.owner == a.owner:
                    continue
                lo = np.maximum(a.mesh.bounds[0], b.mesh.bounds[0])
                hi = np.minimum(a.mesh.bounds[1], b.mesh.bounds[1])
                if (lo > hi).any():
                    continue
                # Nur Vertices im gemeinsamen Quader und nahe an b prüfen
                # (gemessene Eindringtiefen liegen unter 6 mm).
                candidates = np.nonzero(((a.mesh.vertices >= lo) & (a.mesh.vertices <= hi)).all(axis=1))[0]
                if len(candidates) == 0:
                    continue
                distance, _ = cKDTree(b.mesh.vertices).query(a.mesh.vertices[candidates], distance_upper_bound=10.0)
                candidates = candidates[np.isfinite(distance)]
                if len(candidates) == 0:
                    continue
                index, points, triangles = points_inside(b.mesh, a.mesh.vertices, candidates)
                targets = points + b.mesh.face_normals[triangles] * gap_mm
                near = np.linalg.norm(targets - a.mesh.vertices[index], axis=1) <= max_shift_mm
                index, targets = index[near], targets[near]
                if len(index) == 0:
                    continue
                vertices = a.mesh.vertices.copy()
                vertices[index] = targets
                a.mesh.vertices = vertices
                moved += len(index)
        moved_total += moved
        if moved == 0:
            break
    return moved_total


def prepare(mesh) -> None:
    """Degenerierte Flächen der Originaldaten entfernen (vor dem Trennen).

    Keine Duplikat-Entfernung: Einige Muskeln bestehen aus mehreren Hüllen,
    die sich Flächen mit entgegengesetzter Orientierung teilen."""
    mesh.update_faces(mesh.nondegenerate_faces())
    mesh.remove_unreferenced_vertices()


def clean(mesh, max_faces: int):
    """Nach dem Trennen: zusammengerutschte Vertices vereinen, ggf. reduzieren,
    Normalen nach außen. Beim Trennen entstandene flächenlose Splitter bleiben
    drin – sie sind unsichtbar, und ihr Entfernen würde Löcher reißen."""
    import trimesh

    mesh.merge_vertices()
    original = len(mesh.faces)
    if original > max_faces:
        mesh = mesh.simplify_quadric_decimation(face_count=max_faces)
    trimesh.repair.fix_normals(mesh)
    return mesh, original


def cmd_build(args) -> None:
    config_path = REGIONS_DIR / f"{args.region}.json"
    if not config_path.exists():
        sys.exit(f"Keine Regionsdefinition {config_path.relative_to(REPO)}")
    config = json.loads(config_path.read_text(encoding="utf-8"))
    bp = BP3D(args.cache)

    muscles = [m for m in load_muscles() if m["region"] == config["region"]]
    if not muscles:
        sys.exit(f"Keine Muskeln mit region = „{config['region']}“ in muscles.json")
    errors, warnings = validate_muscles(bp, muscles)
    report(errors, warnings)

    caps = config["maxTrianglesPerMesh"]
    parts: list[Part] = []
    for m in muscles:
        for fma in m["meshNodes"]:
            parts.append(Part(fma, bp.names[fma], "Muskeln", bp.load_mesh(fma), cap=int(caps["Muskeln"]), owner=m["id"]))
    for bone in config["bones"]:
        fma = bp.resolve(bone["bp3d"])
        if bp.kind(fma) not in ("bone", "cartilage"):
            print(f"WARNUNG: {fma} ({bone['bp3d']}) ist laut IS-A-Hierarchie kein Knochen/Knorpel, "
                  f"sondern „{bp.kind(fma)}“ – bitte Namen prüfen")
        cap = int(bone.get("maxTriangles", caps["Knochen"]))
        parts.append(Part(fma, bp.names[fma], "Knochen", bp.load_mesh(fma), cap=cap, owner=fma))

    for part in parts:
        prepare(part.mesh)

    gap = float(config.get("separationGap_mm", 0.3))
    if gap > 0:
        print("Trenne sich durchdringende Muskeln …", flush=True)
        max_shift = float(config.get("separationMaxShift_mm", 1.0))
        moved = separate_overlaps(parts, gap, max_shift)
        print(f"  {moved} Vertices verschoben (Abstand {gap} mm, höchstens {max_shift} mm weit)")

    for part in parts:
        # In Millimetern bereinigen: trimeshs Toleranzen sind absolut und
        # würden in Metern echte kleine Dreiecke als degeneriert behandeln.
        part.mesh, part.original_faces = clean(part.mesh, part.cap)

    for part in parts:
        to_scenekit(part.mesh)

    total = sum(len(p.mesh.faces) for p in parts)
    lo = np.min([p.mesh.bounds[0] for p in parts], axis=0)
    hi = np.max([p.mesh.bounds[1] for p in parts], axis=0)
    size = hi - lo
    # Region auf den Boden stellen und horizontal zentrieren.
    offset = np.array([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])

    output = REPO / config["output"]
    write_usdz(output, config, parts, offset)
    write_bones(config, bp)
    write_regions(config, size)

    print(f"\n{'Gruppe':8} {'Knoten':9} {'Dreiecke':>15}  BodyParts3D-Name")
    open_edges = 0
    for p in parts:
        faces = f"{p.original_faces}→{len(p.mesh.faces)}" if p.original_faces != len(p.mesh.faces) else str(len(p.mesh.faces))
        holes = boundary_edges(p.mesh)
        open_edges += holes
        note = f"  ({holes} offene Kanten)" if holes else ""
        print(f"{p.group:8} {p.fma:9} {faces:>15}  {p.bp3d_name}{note}")
    print(f"\nTeile: {len(parts)} ({sum(p.group == 'Muskeln' for p in parts)} Muskelteile, "
          f"{sum(p.group == 'Knochen' for p in parts)} Knochen/Knorpel)")
    print(f"Dreiecke gesamt: {total} (Budget {config['maxTriangles']}), offene Kanten: {open_edges}")
    print(f"Größe (B × H × T): {size[0]:.3f} × {size[1]:.3f} × {size[2]:.3f} m")
    print(f"Datei: {output.relative_to(REPO)} ({output.stat().st_size / 1e6:.1f} MB)")

    problems = check_usdz(output)
    if total > int(config["maxTriangles"]):
        problems.append(f"Dreiecksbudget überschritten: {total} > {config['maxTriangles']}")
    if args.preview:
        write_preview(Path(args.preview), config, muscles, parts, offset, total, bp)
        print(f"Vorschau: {args.preview}/index.html")
    report(problems, [])


def safe_normals(mesh) -> np.ndarray:
    """Vertex-Normalen ohne NaN (flächenlose Splitter haben keine Richtung)."""
    normals = np.nan_to_num(np.asarray(mesh.vertex_normals, dtype=np.float64))
    length = np.linalg.norm(normals, axis=1)
    normals[length < 1e-6] = (0.0, 1.0, 0.0)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    return np.ascontiguousarray(normals, dtype=np.float32)


def write_usdz(output: Path, config: dict, parts: list[Part], offset: np.ndarray) -> None:
    from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, Vt

    output.parent.mkdir(parents=True, exist_ok=True)
    usdc = output.with_suffix(".usdc")
    stage = Usd.Stage.CreateNew(str(usdc))
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1.0)
    stage.GetRootLayer().documentation = (
        f"AnatomyXR Region {config['title']}. 3D-Daten: {ATTRIBUTION}.")

    root_path = Sdf.Path("/" + config["primName"])
    root = UsdGeom.Xform.Define(stage, root_path)
    stage.SetDefaultPrim(root.GetPrim())
    Usd.ModelAPI(root.GetPrim()).SetKind("component")
    # Meshes bleiben im gemeinsamen Körper-Koordinatensystem; nur die Wurzel
    # verschiebt die Region in den Ursprung. So passen Regionen später zusammen.
    root.AddTranslateOp().Set(Gf.Vec3d(*offset.tolist()))
    root.GetPrim().SetCustomDataByKey("anatomyxr:region", config["region"])
    root.GetPrim().SetCustomDataByKey("anatomyxr:source", ATTRIBUTION)

    materials = {}
    for group, color in [("Muskeln", MUSCLE_COLOR), ("Knochen", BONE_COLOR)]:
        name = "Muskel" if group == "Muskeln" else "Knochen"
        material = UsdShade.Material.Define(stage, root_path.AppendPath(f"Materialien/{name}"))
        shader = UsdShade.Shader.Define(stage, material.GetPath().AppendChild("Oberflaeche"))
        shader.CreateIdAttr("UsdPreviewSurface")
        shader.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*color))
        shader.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(0.6)
        shader.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(0.0)
        material.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), "surface")
        materials[group] = material
        UsdGeom.Xform.Define(stage, root_path.AppendChild(group))

    for part in parts:
        mesh = part.mesh
        prim_path = root_path.AppendPath(f"{part.group}/{part.fma}")
        usd_mesh = UsdGeom.Mesh.Define(stage, prim_path)
        points = Vt.Vec3fArray.FromNumpy(np.ascontiguousarray(mesh.vertices, dtype=np.float32))
        usd_mesh.CreatePointsAttr(points)
        usd_mesh.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(len(mesh.faces), 3, dtype=np.int32)))
        usd_mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(np.ascontiguousarray(mesh.faces.ravel(), dtype=np.int32)))
        usd_mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(safe_normals(mesh)))
        usd_mesh.SetNormalsInterpolation(UsdGeom.Tokens.vertex)
        usd_mesh.CreateSubdivisionSchemeAttr(UsdGeom.Tokens.none)
        usd_mesh.CreateOrientationAttr(UsdGeom.Tokens.rightHanded)
        usd_mesh.CreateExtentAttr(UsdGeom.PointBased.ComputeExtent(points))
        prim = usd_mesh.GetPrim()
        prim.SetCustomDataByKey("bp3d:name", part.bp3d_name)
        UsdShade.MaterialBindingAPI.Apply(prim).Bind(materials[part.group])

    stage.GetRootLayer().Save()
    if output.exists():
        output.unlink()
    if not UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(str(usdc)), str(output)):
        sys.exit("USDZ-Paket konnte nicht erstellt werden")
    usdc.unlink()
    normalize_zip_timestamps(output)


def normalize_zip_timestamps(path: Path) -> None:
    """Zeitstempel im ZIP auf 1980-01-01 setzen, damit gleiche Inhalte gleiche
    Dateien ergeben. Ändert nur Header-Felder, Offsets und Ausrichtung bleiben."""
    import struct

    data = bytearray(path.read_bytes())
    fixed = struct.pack("<HH", 0, (0 << 9) | (1 << 5) | 1)  # Zeit 00:00, Datum 1980-01-01
    with zipfile.ZipFile(path) as archive:
        infos = archive.infolist()
    for info in infos:
        local = info.header_offset
        assert data[local:local + 4] == b"PK\x03\x04"
        data[local + 10:local + 14] = fixed
    central = data.rfind(b"PK\x05\x06")
    count, _, start = struct.unpack_from("<HII", data, central + 10)
    offset = start
    for _ in range(count):
        assert data[offset:offset + 4] == b"PK\x01\x02"
        data[offset + 12:offset + 16] = fixed
        name_len, extra_len, comment_len = struct.unpack_from("<HHH", data, offset + 28)
        offset += 46 + name_len + extra_len + comment_len
    path.write_bytes(bytes(data))


def write_bones(config: dict, bp: BP3D) -> None:
    """Knochen der Region in bones.json eintragen (andere Regionen bleiben erhalten),
    damit die App auch Knochen beschriften kann."""
    existing = []
    if BONES_JSON.exists():
        existing = [b for b in json.loads(BONES_JSON.read_text(encoding="utf-8"))["bones"]
                    if b["region"] != config["region"]]
    entries = [{"id": bp.resolve(b["bp3d"]), "latin": b["latin"], "german": b["german"], "region": config["region"]}
               for b in config["bones"]]
    data = {
        "schemaVersion": 1,
        "source": f"Erzeugt von tools/import_bp3d.py aus tools/regions/*.json. 3D-Daten: {ATTRIBUTION}.",
        "bones": sorted(existing, key=lambda b: b["region"]) + entries,
    }
    BONES_JSON.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def write_regions(config: dict, size: np.ndarray) -> None:
    """Region in regions.json eintragen (Reihenfolge, Titel, Asset, Höhe), damit
    die App weiß, welche Regionen es gibt."""
    regions = []
    if REGIONS_JSON.exists():
        regions = [r for r in json.loads(REGIONS_JSON.read_text(encoding="utf-8"))["regions"]
                   if r["id"] != config["region"]]
    regions.append({
        "id": config["region"],
        "title": config["title"],
        "asset": Path(config["output"]).stem,
        "order": int(config.get("order", 99)),
        "heightMeters": round(float(size[1]), 3),
    })
    regions.sort(key=lambda r: (r["order"], r["id"]))
    data = {"schemaVersion": 1, "regions": regions}
    REGIONS_JSON.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def check_usdz(path: Path) -> list[str]:
    """USD-Validatoren (inkl. USDZ-Paketregeln) ausführen und Knotennamen
    gegen muscles.json abgleichen."""
    from pxr import Usd, UsdGeom, UsdValidation

    problems: list[str] = []
    stage = Usd.Stage.Open(str(path))
    registry = UsdValidation.ValidationRegistry()
    validators = registry.GetOrLoadAllValidators()
    for issue in UsdValidation.ValidationContext(validators).Validate(stage):
        if issue.GetType() == UsdValidation.ValidationErrorType.Error:
            problems.append(f"USD-Validierung: {issue.GetErrorAsString()}")
        else:
            print(f"USD-Hinweis: {issue.GetErrorAsString()}")

    meshes = {p.GetName() for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)}
    region = stage.GetDefaultPrim().GetCustomDataByKey("anatomyxr:region")
    for m in load_muscles():
        if m["region"] != region:
            continue
        for node in m["meshNodes"]:
            if node not in meshes:
                problems.append(f"{m['id']}: Knoten {node} fehlt im Asset")
    print(f"USD-Validierung ({len(validators)} Validatoren) und Knotenabgleich: "
          f"{'bestanden' if not problems else 'fehlgeschlagen'}")
    return problems


def glb_to_embedded_gltf(glb: bytes) -> str:
    """GLB (JSON- + BIN-Chunk) in ein einzelnes glTF-JSON mit data:-URI umwandeln."""
    import base64
    import struct

    magic, _, _ = struct.unpack_from("<4sII", glb, 0)
    if magic != b"glTF":
        raise ValueError("keine GLB-Datei")
    offset, chunks = 12, {}
    while offset < len(glb):
        length, kind = struct.unpack_from("<I4s", glb, offset)
        chunks[kind] = glb[offset + 8:offset + 8 + length]
        offset += 8 + length
    gltf = json.loads(chunks[b"JSON"])
    binary = chunks.get(b"BIN\x00", b"")
    gltf["buffers"] = [{"byteLength": len(binary),
                        "uri": "data:application/octet-stream;base64," + base64.b64encode(binary).decode("ascii")}]
    return json.dumps(gltf, separators=(",", ":"))


def write_preview(directory: Path, config: dict, muscles: list[dict], parts: list[Part], offset: np.ndarray,
                  total: int, bp: BP3D) -> None:
    """Browser-Vorschau: glTF mit denselben Knotennamen plus index.html (three.js).

    index.html ist ein Seitenfragment ohne <!doctype>, passend zum Artifact-Format;
    lokal z. B. mit `python -m http.server` im Verzeichnis öffnen."""
    import trimesh

    directory.mkdir(parents=True, exist_ok=True)
    materials = {
        group: trimesh.visual.material.PBRMaterial(
            name=group, baseColorFactor=[*color, 1.0], roughnessFactor=0.6, metallicFactor=0.0)
        for group, color in [("Muskeln", MUSCLE_COLOR), ("Knochen", BONE_COLOR)]
    }
    scene = trimesh.Scene()
    for part in parts:
        mesh = part.mesh.copy()
        mesh.apply_translation(offset)
        mesh.visual = trimesh.visual.TextureVisuals(material=materials[part.group])
        scene.add_geometry(mesh, node_name=part.fma, geom_name=part.fma)
    # glTF als JSON mit eingebettetem Puffer: Artifact-Seiten liefern nur Web-Typen
    # wie .json aus; three.js erkennt das Format am Inhalt.
    model = f"{config['region']}.gltf.json"
    (directory / model).write_text(glb_to_embedded_gltf(scene.export(file_type="glb", include_normals=True)))

    data = {
        "title": config["title"],
        "asset": Path(config["output"]).name,
        "model": model,
        "triangles": total,
        "muscles": [{
            "id": m["id"], "latin": m["latin"], "german": m["german"], "layer": m["layer"],
            "origin": m["origin"], "insertion": m["insertion"], "innervation": m["innervation"],
            "action": m["action"], "verified": m["verified"],
            "nodes": [{"fma": n, "bp3d": bp.names[n]} for n in m["meshNodes"]],
        } for m in muscles],
        "bones": [{"fma": bp.resolve(b["bp3d"]), "bp3d": b["bp3d"], "latin": b["latin"], "german": b["german"]}
                  for b in config["bones"]],
    }
    template = (REPO / "tools" / "preview" / "region_preview.html").read_text(encoding="utf-8")
    payload = json.dumps(data, ensure_ascii=False).replace("</", "<\\/")
    html = template.replace("__TITLE__", f"{config['title']}-Vorschau").replace("/*__DATA__*/null", payload)
    (directory / "index.html").write_text(html, encoding="utf-8")


# ---------------------------------------------------------------------------


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cache", type=Path, default=DEFAULT_CACHE, help="Verzeichnis mit den BodyParts3D-Rohdaten")
    sub = parser.add_subparsers(dest="command", required=True)
    dl = sub.add_parser("download", help="Rohdaten herunterladen (~150 MB)")
    dl.add_argument("--force", action="store_true", help="vorhandene Dateien neu laden")
    sub.add_parser("inventory", help="alle Muskeln und Knochen auflisten")
    sub.add_parser("check", help="muscles.json gegen BodyParts3D prüfen")
    build = sub.add_parser("build", help="Region als USDZ exportieren")
    build.add_argument("region", help="Name der Regionsdefinition in tools/regions/")
    build.add_argument("--preview", help="Verzeichnis für eine Browser-Vorschau (GLB + index.html)")
    args = parser.parse_args()
    {"download": cmd_download, "inventory": cmd_inventory, "check": cmd_check, "build": cmd_build}[args.command](args)


if __name__ == "__main__":
    main()
