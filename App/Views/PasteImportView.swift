import PhotosUI
import SpamCore
import SwiftUI

/// Imports numbers from any pasted text. iOS does not give apps the system's blocked list
/// or the call history, so the person pastes the numbers or reads them from screenshots of those lists.
struct PasteImportView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var label = ""
    @State private var action = SpamRule.Action.block
    @State private var found = NumberExtractor.Result()
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var isReading = false
    @State private var readNote: String?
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

                Section {
                    PhotosPicker(selection: $pickedItems, maxSelectionCount: 20, matching: .images) {
                        Label("Ler de capturas de tela", systemImage: "text.viewfinder")
                    }
                    .disabled(isReading)
                    if isReading { ProgressView() }
                    if let readNote { Text(readNote).font(.footnote).foregroundStyle(.secondary) }
                } footer: {
                    Text("Tire capturas de Ajustes > Telefone > Contatos bloqueados (ou de Telefone > Recentes) e escolha todas aqui. O texto é lido no aparelho e vai para a caixa acima, onde você pode corrigir.")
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
            .onChange(of: pickedItems) { items in
                guard !items.isEmpty else { return }
                Task { await read(items) }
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

extension PasteImportView {
    /// Appends the text of each chosen screenshot to the editor, so the usual scan and review follow.
    @MainActor
    fileprivate func read(_ items: [PhotosPickerItem]) async {
        isReading = true
        readNote = nil
        var chunks: [String] = []
        var failed = 0
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { failed += 1; continue }
                let recognized = try await Task.detached(priority: .userInitiated) {
                    try ScreenshotTextReader.text(from: data)
                }.value
                if recognized.isEmpty { failed += 1 } else { chunks.append(recognized) }
            } catch {
                failed += 1
            }
        }
        pickedItems = []
        if !chunks.isEmpty { text += (text.isEmpty ? "" : "\n") + chunks.joined(separator: "\n") }
        if failed > 0 { readNote = "\(failed) de \(items.count) imagens sem texto legível." }
        isReading = false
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
