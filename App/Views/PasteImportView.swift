import SpamCore
import SwiftUI

/// Imports numbers from any pasted text. iOS does not give apps the system's blocked list
/// or the call history, so the person copies the numbers from wherever they have them.
struct PasteImportView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var label = ""
    @State private var action = SpamRule.Action.block
    @State private var found = NumberExtractor.Result()
    private let maxVisible = 200

    private var newNumbers: [PhoneNumber] {
        found.numbers.filter { store.book.rule(containing: $0) == nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("Texto com os números")
                } footer: {
                    Text("Cole uma lista, uma mensagem ou suas anotações. O app acha os números com DDD e ignora o resto.")
                }

                if !found.numbers.isEmpty {
                    Section {
                        Picker("Ação", selection: $action) {
                            Text("Bloquear").tag(SpamRule.Action.block)
                            Text("Só identificar").tag(SpamRule.Action.identify)
                        }
                        TextField("Rótulo (opcional)", text: $label)
                    }
                    Section("Encontrados (\(found.numbers.count))") {
                        ForEach(found.numbers.prefix(maxVisible), id: \.self) { number in
                            FoundRow(number: number, isListed: store.book.rule(containing: number) != nil)
                        }
                        if found.numbers.count > maxVisible {
                            Text("E mais \(found.numbers.count - maxVisible).").foregroundStyle(.secondary)
                        }
                    }
                }

                if !found.unrecognized.isEmpty {
                    Section {
                        ForEach(Array(found.unrecognized.prefix(maxVisible).enumerated()), id: \.offset) { _, item in
                            Text(item).monospacedDigit().foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Não reconhecidos (\(found.unrecognized.count))")
                    } footer: {
                        Text("Faltou o DDD ou o número está incompleto. Corrija no texto para incluir.")
                    }
                }
            }
            .navigationTitle("Colar números")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Adicionar \(newNumbers.count)") {
                        store.importNumbers(newNumbers, label: label, action: action)
                        dismiss()
                    }
                    .disabled(newNumbers.isEmpty)
                }
            }
            .task(id: text) {
                // Waits for a pause in typing, then scans off the main thread: pasted text can be long.
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                let snapshot = text
                let result = await Task.detached(priority: .userInitiated) {
                    NumberExtractor.extract(from: snapshot)
                }.value
                if !Task.isCancelled { found = result }
            }
        }
    }
}

private struct FoundRow: View {
    let number: PhoneNumber
    let isListed: Bool

    var body: some View {
        HStack {
            Text(number.formatted).monospacedDigit()
            Spacer()
            Text(isListed ? "já na lista" : Origin(number).title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
