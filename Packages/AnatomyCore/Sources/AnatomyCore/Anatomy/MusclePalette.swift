import Foundation

/// Unterscheidbare Muskelfarben (warme Rot-, Rosé- und Brauntöne), damit
/// benachbarte Muskeln klar voneinander abgrenzbar sind. Dieselbe Reihenfolge
/// wie in der Browser-Vorschau (`tools/preview/region_preview.html`).
public enum MusclePalette {
    /// sRGB-Farben als 0xRRGGBB.
    public static let colors: [UInt32] = [
        0xB3262D, 0xD4612F, 0x8F2850, 0xC98A3C, 0x7C1F22, 0xE07563,
        0xA9513B, 0xC93E5A, 0x86512C, 0xD97F90, 0x9B3A2A, 0xE39A52,
    ]

    /// Farbe für den Muskel an Position `index` einer Region (Reihenfolge von
    /// `AnatomyCatalog.muscles(inRegion:)`), als sRGB-Komponenten 0…1.
    public static func rgb(at index: Int) -> (red: Double, green: Double, blue: Double) {
        let value = colors[((index % colors.count) + colors.count) % colors.count]
        return (
            Double((value >> 16) & 0xFF) / 255,
            Double((value >> 8) & 0xFF) / 255,
            Double(value & 0xFF) / 255
        )
    }
}
