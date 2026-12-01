import SwiftUI

/// Lizenz- und Quellenhinweise (Pflichtangabe für BodyParts3D, CC BY 4.0).
struct AboutView: View {
    var body: some View {
        List {
            Section("3D-Modelle") {
                Text("BodyParts3D, © The Database Center for Life Science, lizenziert unter Creative Commons Namensnennung 4.0 International (CC BY 4.0).")
                Link("Lizenz CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/deed.de")!)
                Link("BodyParts3D (Datenquelle)", destination: URL(string: "https://dbarchive.biosciencedbc.jp/en/bodyparts3d/download.html")!)
                Text("Verändert: Muskeln an Kontaktstellen leicht getrennt, Polygonzahl reduziert, auf Meter und Y-oben umgerechnet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Inhalte") {
                Text("Ursprung, Ansatz, Innervation und Funktion wurden von Claude vorbefüllt und sind ungeprüft, solange sie als „unbestätigt“ markiert sind. Bitte mit dem Lehrbuch abgleichen.")
            }
            Section("Fehlende Muskeln") {
                Text("BodyParts3D 4.0 enthält M. latissimus dorsi, M. rectus abdominis, M. obliquus internus abdominis, M. transversus abdominis und M. quadratus lumborum nicht.")
            }
            Section("App") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
                Text("Nur für den Eigengebrauch.")
            }
        }
        .navigationTitle("Über AnatomyXR")
    }
}
