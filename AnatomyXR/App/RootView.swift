import SwiftUI
import UIKit

/// Wurzel der App: Modell (Hand oder Brille) oder Controller-Diagnose.
/// Die Menü-Taste schaltet Modell › Brillen-Einstellungen › Diagnose durch.
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            switch app.mode {
            case .inspect, .headsetSettings:
                if app.usesHeadset, let stereo = app.stereo {
                    stereoView(stereo)
                } else {
                    monoView
                }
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

    private func stereoView(_ stereo: StereoController) -> some View {
        StereoScreen(controller: stereo)
            .ignoresSafeArea()
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .onAppear { stereo.start() }
            .onDisappear { stereo.stop() }
            // Ohne Controller: Tippen = A, lange drücken = zurück zur Hand-Ansicht.
            .onTapGesture { app.handle(.confirm) }
            .onLongPressGesture { app.setDisplayMode(.hand) }
    }

    @ViewBuilder
    private var monoView: some View {
        if let mono = app.mono {
            InspectScreen(controller: mono)
                .ignoresSafeArea()
                .onAppear { mono.start() }
                .onDisappear { mono.stop() }
                // Ohne Controller: Tippen = A.
                .onTapGesture { app.handle(.confirm) }
                .overlay(alignment: .topTrailing) {
                    VStack(spacing: 12) {
                        Button("Brille", systemImage: "visionpro") {
                            app.setDisplayMode(.headset)
                        }
                        .disabled(app.stereo == nil)
                        Button("Diagnose", systemImage: "gamecontroller") {
                            app.show(.diagnostics)
                        }
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding()
                }
                .overlay(alignment: .bottom) {
                    if let error = app.stereoError {
                        Text("Brillen-Modus nicht verfügbar: \(error)")
                            .font(.footnote)
                            .padding(10)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                            .padding()
                    }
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
