import AnatomyCore
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// Verwaltung am iPhone (nicht in der Brille): Lernstand, Tastenbelegung,
/// Controller-Diagnose und Lizenzhinweise.
struct ManageView: View {
    @Environment(AppModel.self) private var app
    @State private var importing = false
    @State private var pendingImport: Data?
    @State private var confirmReset = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                learningSection
                Section("Tastenbelegung") {
                    ForEach(BindingContext.allCases, id: \.self) { context in
                        NavigationLink {
                            BindingEditorView(context: context)
                        } label: {
                            LabeledContent(context.title, value: app.bindings.profile.isCustomized(context) ? "angepasst" : "Standard")
                        }
                    }
                }
                Section("Controller") {
                    NavigationLink("Controller-Diagnose") { ControllerDiagnosticsView() }
                }
                Section {
                    NavigationLink("Über AnatomyXR") { AboutView() }
                }
            }
            .navigationTitle("Verwaltung")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Modell", systemImage: "figure.arms.open") { app.show(.scene) }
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
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case let .success(url):
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        pendingImport = try Data(contentsOf: url)
                    } catch {
                        message = "Datei nicht lesbar: \(error.localizedDescription)"
                    }
                case let .failure(error):
                    message = error.localizedDescription
                }
            }
            .confirmationDialog("Lernstand ersetzen?", isPresented: Binding(
                get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }
            ), titleVisibility: .visible) {
                Button("Ersetzen", role: .destructive) {
                    if let data = pendingImport {
                        do {
                            try app.deck.importJSON(data)
                            message = "Lernstand importiert."
                        } catch {
                            message = "Import fehlgeschlagen: \(error.localizedDescription)"
                        }
                    }
                    pendingImport = nil
                }
            } message: {
                Text("Der aktuelle Lernstand wird vollständig durch die Datei ersetzt.")
            }
            .confirmationDialog("Lernstand zurücksetzen?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Alles löschen", role: .destructive) {
                    app.deck.reset()
                    message = "Lernstand gelöscht."
                }
            } message: {
                Text("Alle gelernten Muskeln und Karten gehen verloren. Vorher exportieren?")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
    }

    private var learningSection: some View {
        let deck = app.deck.deck
        let due = deck.dueCount(at: .now)
        return Section("Lernstand") {
            LabeledContent("Gelernte Muskeln", value: "\(deck.learnedMuscles.count)")
            LabeledContent("Karten", value: "\(deck.cards.count)")
            LabeledContent("Heute fällig", value: "\(due)")
            if let error = app.deck.storageError {
                Text("Speicherproblem: \(error)").font(.footnote).foregroundStyle(.red)
            }
            ShareLink(item: DeckExport(store: app.deck), preview: SharePreview("AnatomyXR-Lernstand.json")) {
                Label("Exportieren (JSON)", systemImage: "square.and.arrow.up")
            }
            Button("Importieren …", systemImage: "square.and.arrow.down") { importing = true }
            Button("Zurücksetzen …", systemImage: "trash", role: .destructive) { confirmReset = true }
        }
    }
}

/// Lernstand als JSON-Datei zum Teilen.
struct DeckExport: Transferable {
    let data: Data

    @MainActor
    init(store: DeckStore) {
        data = (try? store.exportJSON()) ?? Data()
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName("AnatomyXR-Lernstand.json")
    }
}
