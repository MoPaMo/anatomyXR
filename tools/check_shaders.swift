// Übersetzt die zur Laufzeit kompilierten Metal-Shader schon im CI, damit
// Syntaxfehler nicht erst auf dem iPhone auffallen.
//
//     swift tools/check_shaders.swift [AnatomyXR/Stereo/StereoShaders.metal.txt]
//
// Läuft nur auf macOS (Metal). Exit-Code 1 bei Fehlern.
import Foundation
import Metal

let path = CommandLine.arguments.dropFirst().first ?? "AnatomyXR/Stereo/StereoShaders.metal.txt"
let required = ["background_vertex", "background_fragment", "fullscreen_vertex", "composite_fragment"]

guard let device = MTLCreateSystemDefaultDevice() else {
    print("WARNUNG: kein Metal-Gerät auf diesem Runner – Shader-Prüfung übersprungen")
    exit(0)
}
do {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    let library = try device.makeLibrary(source: source, options: nil)
    let missing = required.filter { !library.functionNames.contains($0) }
    if !missing.isEmpty {
        print("FEHLER: Shader-Funktionen fehlen: \(missing.joined(separator: ", "))")
        exit(1)
    }
    print("Shader in Ordnung (\(device.name)): \(library.functionNames.sorted().joined(separator: ", "))")
} catch {
    print("FEHLER: \(path) lässt sich nicht übersetzen:\n\(error)")
    exit(1)
}
