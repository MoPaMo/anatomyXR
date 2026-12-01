import AnatomyCore
import SwiftUI

/// Belegungs-Editor: Zeile antippen, dann die gewünschte Taste am Controller
/// drücken (für Kombinationen die andere Taste dabei gedrückt halten).
struct BindingEditorView: View {
    @Environment(AppModel.self) private var app
    let context: BindingContext
    @State private var refused = false

    var body: some View {
        let list = app.bindings.profile.bindings(for: context)
        List {
            Section {
                ForEach(Array(list.enumerated()), id: \.offset) { index, binding in
                    row(index: index, binding: binding)
                }
            } footer: {
                Text("Zeile antippen und dann die Taste am Controller drücken. Ist die Taste schon belegt, tauschen beide Aktionen. „Kurz/lang“ schaltet um, ob kurz oder lang gedrückt wird. Die Xbox- und die Ansicht-Taste lösen iOS-Funktionen aus und eignen sich nicht.")
            }
            Section {
                Button("Standardbelegung wiederherstellen", role: .destructive) {
                    app.resetBindings(context)
                }
                .disabled(!app.bindings.profile.isCustomized(context))
            }
        }
        .navigationTitle(context.title)
        .onDisappear { app.cancelCapture() }
        .alert("Diese Kombination ist schon belegt.", isPresented: $refused) {
            Button("OK") {}
        }
    }

    private func row(index: Int, binding: InputBinding) -> some View {
        let waiting = app.capturing.map { $0.context == context && $0.index == index } ?? false
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(binding.action.displayName)
                Text(waiting ? "Taste am Controller drücken …" : binding.buttonDescription)
                    .font(.footnote)
                    .foregroundStyle(waiting ? Color.accentColor : Color.secondary)
            }
            Spacer()
            if binding.trigger != .hold {
                Button(binding.trigger == .press ? "kurz" : "lang") {
                    refused = !app.toggleTrigger(context, index: index)
                }
                .buttonStyle(.bordered)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if waiting {
                app.cancelCapture()
            } else {
                app.startCapture(context, index: index)
            }
        }
    }
}
