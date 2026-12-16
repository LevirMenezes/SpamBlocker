import SpamCore
import SwiftUI
import UniformTypeIdentifiers

struct RuleListView: View {
    @EnvironmentObject private var store: RuleStore
    @State private var search = ""
    @State private var isAdding = false
    @State private var isImporting = false

    private var visibleRules: [SpamRule] {
        guard !search.isEmpty else { return store.book.rules }
        let digits = search.filter(\.isNumber)
        return store.book.rules.filter { rule in
            rule.label.localizedCaseInsensitiveContains(search)
                || (!digits.isEmpty && (String(rule.first.value).contains(digits) || String(rule.last.value).contains(digits)))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if store.isExtensionEnabled == false {
                    Label("O bloqueio está desligado. Veja a aba Status.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                ForEach(visibleRules) { rule in
                    RuleRow(rule: rule)
                }
                .onDelete { offsets in
                    let rules = visibleRules
                    store.remove(ids: Set(offsets.map { rules[$0].id }))
                }
            }
            .overlay {
                if visibleRules.isEmpty {
                    Text(search.isEmpty ? "Nenhum número ainda.\nToque em + para adicionar." : "Nada encontrado.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                }
            }
            .searchable(text: $search, prompt: "Número ou rótulo")
            .navigationTitle("Números")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { isImporting = true } label: { Label("Importar CSV", systemImage: "square.and.arrow.down") }
                    Button { isAdding = true } label: { Label("Adicionar", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $isAdding) { AddRuleView() }
            .sheet(item: $store.importReport) { ImportReportView(report: $0) }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                switch result {
                case .success(let url): Task { await store.importCSV(from: url) }
                case .failure(let error): store.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

private struct RuleRow: View {
    let rule: SpamRule

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(rule.isRange ? "\(rule.first.formatted) até \(rule.last.formatted)" : rule.first.formatted)
                    .monospacedDigit()
                Text(rule.label).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: rule.action == .block ? "hand.raised.fill" : "tag.fill")
                .foregroundStyle(rule.action == .block ? Color.red : Color.blue)
                .accessibilityLabel(rule.action == .block ? "Bloqueado" : "Identificado")
        }
    }
}

private struct ImportReportView: View {
    let report: RuleStore.ImportReport
    @Environment(\.dismiss) private var dismiss
    private let maxVisible = 200

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Importadas", value: "\(report.imported)")
                    LabeledContent("Recusadas", value: "\(report.issues.count)")
                }
                if !report.issues.isEmpty {
                    Section("Linhas recusadas") {
                        ForEach(Array(report.issues.prefix(maxVisible).enumerated()), id: \.offset) { _, issue in
                            Text("Linha \(issue.line): \(issue.message)")
                        }
                        if report.issues.count > maxVisible {
                            Text("E mais \(report.issues.count - maxVisible).").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Importação")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fechar") { dismiss() } }
        }
    }
}
