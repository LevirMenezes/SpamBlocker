import SpamCore
import SwiftUI

/// Patterns found in the person's own list: where blocked numbers come from and which
/// blocks of numbers deserve a single range rule.
struct PatternsView: View {
    @EnvironmentObject private var store: RuleStore
    @State private var pending: Patterns.Suggestion?
    @State private var isConfirmingAll = false

    var body: some View {
        let suggestions = store.suggestions
        let origins = Patterns.origins(in: store.book)
        NavigationStack {
            List {
                Section {
                    if suggestions.isEmpty {
                        Text("Nenhuma sugestão por enquanto.").foregroundStyle(.secondary)
                    }
                    ForEach(suggestions) { suggestion in
                        Button { pending = suggestion } label: { SuggestionRow(suggestion: suggestion) }
                    }
                    if suggestions.count > 1 {
                        Button("Aplicar todas (\(suggestions.count))") { isConfirmingAll = true }
                    }
                } header: {
                    Text("Sugestões")
                } footer: {
                    Text("Quando \(Patterns.minimumRules) ou mais números bloqueados só mudam nos 4 últimos dígitos, "
                        + "o golpe costuma usar o bloco inteiro. Bloquear o bloco pega os próximos números também.")
                }
                Section("Origem dos bloqueados") {
                    if origins.isEmpty {
                        Text("Bloqueie alguns números para ver de onde vêm.").foregroundStyle(.secondary)
                    }
                    ForEach(origins) { item in
                        LabeledContent(item.origin.title, value: "\(item.rules)")
                    }
                }
            }
            .navigationTitle("Padrões")
            .confirmationDialog(
                "Bloquear o bloco inteiro?", isPresented: isConfirming, titleVisibility: .visible, presenting: pending
            ) { suggestion in
                Button("Bloquear \(Patterns.blockSize.formatted()) números") { store.apply([suggestion]) }
                Button("Cancelar", role: .cancel) {}
            } message: { suggestion in
                Text("\(suggestion.first.formatted) até \(suggestion.last.formatted). "
                    + "As \(suggestion.replaces.count) regras desse bloco viram uma só.")
            }
            .confirmationDialog(
                "Bloquear \(suggestions.count) blocos inteiros?", isPresented: $isConfirmingAll, titleVisibility: .visible
            ) {
                Button("Bloquear \((Patterns.blockSize * Int64(suggestions.count)).formatted()) números") {
                    store.apply(suggestions)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Cada bloco vira uma regra só. Números legítimos desses blocos também deixam de tocar.")
            }
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })
    }
}

private struct SuggestionRow: View {
    let suggestion: Patterns.Suggestion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(suggestion.first.formatted) até \(suggestion.last.formatted)")
                .monospacedDigit()
                .foregroundStyle(.primary)
            Text("\(suggestion.replaces.count) números seus neste bloco · \(suggestion.label)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
