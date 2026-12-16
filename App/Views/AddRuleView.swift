import SpamCore
import SwiftUI

struct AddRuleView: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = Mode.single
    @State private var first = ""
    @State private var last = ""
    @State private var label = ""
    @State private var action = SpamRule.Action.block
    @State private var errorMessage: String?

    enum Mode: CaseIterable {
        case single, range, prefix

        var title: String {
            switch self {
            case .single: return "Número"
            case .range: return "Faixa"
            case .prefix: return "Prefixo"
            }
        }
    }

    private var preview: String? {
        guard let range = try? numbers() else { return nil }
        let (start, end) = range
        guard start != end else { return start.formatted }
        let count = (end.value - start.value + 1).formatted()
        return "\(start.formatted) até \(end.formatted) (\(count) números)"
    }

    private var firstPlaceholder: String {
        switch mode {
        case .single: return "Número com DDD"
        case .range: return "Primeiro número"
        case .prefix: return "Começo do número (ex.: 11 4003)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField(firstPlaceholder, text: $first)
                        .keyboardType(.phonePad)
                    if mode == .range {
                        TextField("Último número", text: $last).keyboardType(.phonePad)
                    }
                } footer: {
                    VStack(alignment: .leading) {
                        if let preview { Text("Será salvo como \(preview)") }
                        switch mode {
                        case .single: EmptyView()
                        case .range: Text("Até \(SpamRule.maxRange) números por faixa.")
                        case .prefix:
                            Text("Bloqueia todos os números que começam assim, até \(SpamRule.maxRange) por prefixo. "
                                + "O iOS não aceita um DDD inteiro: são milhões de números.")
                        }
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

    private func numbers() throws -> (PhoneNumber, PhoneNumber) {
        switch mode {
        case .single:
            let number = try PhoneNumber(parsing: first)
            return (number, number)
        case .range:
            return (try PhoneNumber(parsing: first), try PhoneNumber(parsing: last))
        case .prefix:
            let range = try NumberPrefix.range(parsing: first)
            return (range.first, range.last)
        }
    }

    private func save() {
        do {
            let (start, end) = try numbers()
            try store.add(SpamRule(first: start, last: end, label: label, action: action))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
