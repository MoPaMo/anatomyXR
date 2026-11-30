import SwiftUI

/// Wurzel der App. In Meilenstein 1 nur der Diagnose-Screen; das Modus-Menü
/// (Lernen / Inspizieren / Abfragen) kommt in späteren Meilensteinen dazu.
struct RootView: View {
    var body: some View {
        NavigationStack {
            ControllerDiagnosticsView()
        }
    }
}
