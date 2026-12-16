import SpamCore
import SwiftUI

struct StatusView: View {
    @EnvironmentObject private var store: RuleStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Bloqueio no iOS", value: extensionText)
                    Button("Abrir Ajustes") { Task { await store.openSettings() } }
                } footer: {
                    Text("Ative o app na lista de bloqueio e identificação de chamadas.")
                }
                Section {
                    LabeledContent("Números na lista", value: "\(store.book.numberCount)")
                    LabeledContent("Última atualização", value: syncText)
                    Button("Atualizar agora") { Task { await store.sync() } }
                        .disabled(store.syncState == .syncing)
                    if case .failed(let message) = store.syncState {
                        Text(message).foregroundStyle(.red)
                    }
                }
                Section {
                    LabeledContent("Pasta compartilhada", value: store.hasSharedFolder ? "OK" : "Indisponível")
                } footer: {
                    if !store.hasSharedFolder {
                        Text("A assinatura removeu o App Group. Os números desta tela não chegam ao iOS: só vale a lista seed.csv incluída no build.")
                    }
                }
            }
            .navigationTitle("Status")
            .task { await store.refreshStatus() }
        }
    }

    private var extensionText: String {
        switch store.isExtensionEnabled {
        case true?: return "Ligado"
        case false?: return "Desligado"
        case nil: return "Desconhecido"
        }
    }

    private var syncText: String {
        switch store.syncState {
        case .idle: return "Ainda não"
        case .syncing: return "Atualizando…"
        case .synced(let date): return date.formatted(date: .omitted, time: .shortened)
        case .failed: return "Falhou"
        }
    }
}
