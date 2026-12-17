import SpamCore
import SwiftUI
import UniformTypeIdentifiers

struct RuleListView: View {
    @EnvironmentObject private var store: RuleStore
    @State private var search = ""
    @State private var isAdding = false
    @State private var isImporting = false
    @State private var isPasting = false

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
                    Menu {
                        Button { isPasting = true } label: { Label("Colar números", systemImage: "doc.on.clipboard") }
                        Button { isImporting = true } label: { Label("Arquivo CSV", systemImage: "doc.text") }
                    } label: {
                        Label("Importar", systemImage: "square.and.arrow.down")
                    }
                    Button { isAdding = true } label: { Label("Adicionar", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $isAdding) { AddRuleView() }
            .sheet(isPresented: $isPasting) { PasteImportView() }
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
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirming = false
    private let maxVisible = 200

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Importadas", value: "\(report.imported)")
                    LabeledContent("Recusadas", value: "\(report.issues.count)")
                }
                if !report.newSuggestions.isEmpty {
                    Section {
                        ForEach(report.newSuggestions) { suggestion in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(suggestion.first.formatted) até \(suggestion.last.formatted)").monospacedDigit()
                                Text("\(suggestion.replaces.count) números seus neste bloco")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Button("Bloquear \(report.newSuggestions.count == 1 ? "o bloco" : "os \(report.newSuggestions.count) blocos")") {
                            isConfirming = true
                        }
                    } header: {
                        Text("Padrões encontrados")
                    } footer: {
                        Text("Os números importados se repetem nesses blocos. Você também pode decidir depois na aba Padrões.")
                    }
                }
                if !report.issues.isEmpty {
                    Section("Recusados") {
                        ForEach(Array(report.issues.prefix(maxVisible).enumerated()), id: \.offset) { _, issue in
                            Text(issue)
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
            .confirmationDialog("Bloquear os blocos inteiros?", isPresented: $isConfirming, titleVisibility: .visible) {
                Button("Bloquear \((Patterns.blockSize * Int64(report.newSuggestions.count)).formatted()) números") {
                    // Applies the current suggestions for these blocks, in case the list changed meanwhile.
                    let ids = Set(report.newSuggestions.map(\.id))
                    store.apply(store.suggestions.filter { ids.contains($0.id) })
                    dismiss()
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Números legítimos desses blocos também deixam de tocar.")
            }
        }
    }
}
