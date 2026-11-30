import SwiftUI
import UIKit

/// Wurzel der App: Inspizieren-Modus oder Controller-Diagnose.
/// Die Menü-Taste am Controller wechselt zwischen beiden.
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            switch app.mode {
            case .inspect:
                inspectView
            case .diagnostics:
                NavigationStack {
                    ControllerDiagnosticsView()
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Modell", systemImage: "figure.arms.open") {
                                    app.show(.inspect)
                                }
                            }
                        }
                        .safeAreaInset(edge: .bottom) {
                            Text("Menü-Taste am Controller: zurück zum Modell")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(8)
                                .frame(maxWidth: .infinity)
                                .background(.bar)
                        }
                }
            }
        }
        .onAppear {
            // In der Brille zählen Gamepad-Eingaben nicht als Berührung.
            UIApplication.shared.isIdleTimerDisabled = true
        }
    }

    @ViewBuilder
    private var inspectView: some View {
        if let inspect = app.inspect {
            InspectScreen(controller: inspect)
                .ignoresSafeArea()
                .onAppear { inspect.start() }
                .onDisappear { inspect.stop() }
                // Mono-Modus ohne Controller: Tippen = A.
                .onTapGesture { app.handle(.confirm) }
                .overlay(alignment: .topTrailing) {
                    Button("Diagnose", systemImage: "gamecontroller") {
                        app.show(.diagnostics)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
                    .padding()
                }
        } else {
            ContentUnavailableView(
                "Modell nicht geladen",
                systemImage: "exclamationmark.triangle",
                description: Text(app.loadError ?? "Unbekannter Fehler")
            )
        }
    }
}
