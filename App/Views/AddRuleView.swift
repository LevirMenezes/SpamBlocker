import SpamCore
import SwiftUI

struct AddRuleView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    @State private var isRange = false
    @State private var first = ""
    @State private var last = ""
    @State private var label = ""
    @State private var action = SpamRule.Action.block
    @State private var errorMessage: String?

    private var preview: String? {
        guard let number = try? PhoneNumber(parsing: first) else { return nil }
        guard isRange else { return number.formatted }
        guard let end = try? PhoneNumber(parsing: last) else { return nil }
        return "\(number.formatted) até \(end.formatted)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Faixa de números", isOn: $isRange)
                    TextField(isRange ? "Primeiro número" : "Número com DDD", text: $first)
                        .keyboardType(.phonePad)
                    if isRange {
                        TextField("Último número", text: $last).keyboardType(.phonePad)
                    }
                } footer: {
                    VStack(alignment: .leading) {
                        if let preview { Text("Será salvo como \(preview)") }
                        if isRange { Text("Até \(SpamRule.maxRange) números por faixa.") }
                    }
                }
                Section {
                    Picker("Ação", selection: $action) {
                        Text("Bloquear").tag(SpamRule.Action.block)
                        Text("Só identificar").tag(SpamRule.Action.identify)
                    }
                    .pickerStyle(.segmented)
                    TextField("Rótulo (ex.: Banco X)", text: $label)
                } footer: {
                    Text(action == .block
                        ? "O telefone não toca."
                        : "O telefone toca e mostra o rótulo, se o número não estiver nos seus contatos.")
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Novo número")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salvar", action: save) }
            }
        }
    }

    private func save() {
        do {
            let start = try PhoneNumber(parsing: first)
            let end = try isRange ? PhoneNumber(parsing: last) : start
            try store.add(SpamRule(first: start, last: end, label: label, action: action))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
