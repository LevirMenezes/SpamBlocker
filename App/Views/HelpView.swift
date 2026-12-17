import SwiftUI

/// Step-by-step guide. Opens on the first launch and stays available as a tab.
struct HelpView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("1. Ligue o bloqueio") {
                    Step(icon: "checkmark.shield", text: "Na aba Status, toque em Abrir Ajustes e ative o Bloqueador.")
                    Step(icon: "folder", text: "Confira se \"Pasta compartilhada\" mostra OK. Se mostrar Indisponível, "
                        + "a lista desta tela não chega ao iOS.")
                }
                Section("2. Adicione números") {
                    Step(icon: "plus", text: "Na aba Números, toque em + e escolha o tipo:")
                    Step(icon: "phone", text: "Número: um telefone com DDD, como 11 98765-4321.")
                    Step(icon: "arrow.left.and.right", text: "Faixa: do primeiro ao último número, até 10.000.")
                    Step(icon: "text.cursor", text: "Prefixo: o começo do número, como 11 4003. "
                        + "Bloqueia todos que começam assim, até 10.000.")
                    Step(icon: "hand.raised", text: "Bloquear: o telefone não toca.")
                    Step(icon: "tag", text: "Só identificar: o telefone toca e mostra o rótulo, "
                        + "se o número não estiver nos seus contatos.")
                }
                Section("3. Use os padrões") {
                    Step(icon: "chart.bar", text: "A aba Padrões mostra de qual DDD vêm os números que você bloqueou.")
                    Step(icon: "wand.and.stars", text: "A análise roda sozinha a cada mudança. Quando 3 números seus só "
                        + "mudam no final, a aba ganha um número vermelho e sugere bloquear o bloco inteiro. "
                        + "Golpes costumam trocar de número dentro do mesmo bloco.")
                }
                Section("4. Importe uma lista") {
                    Step(icon: "doc.on.clipboard", text: "Na aba Números, toque em Importar > Colar números e cole "
                        + "qualquer texto: uma lista, uma mensagem, suas anotações. O app acha os números com DDD.")
                    Step(icon: "phone", text: "Os bloqueados nos Ajustes do iPhone não podem ser lidos pelo app. "
                        + "Para trazê-los, tire capturas de Ajustes > Telefone > Contatos bloqueados e use Importar > Colar números > Ler de capturas de tela.")
                    Step(icon: "doc.text", text: "Ou escolha Importar > Arquivo CSV. Uma linha por regra:")
                    Text("numero;rotulo;acao\n11 98765-4321;Banco X;identificar\n0303 123*;Telemarketing;bloquear\n"
                        + "1130000000..1130000099;Central;bloquear")
                        .font(.caption.monospaced())
                }
                Section {
                    Step(icon: "map", text: "Bloquear um DDD ou uma região inteira: o iOS só aceita números completos, "
                        + "e um DDD tem milhões deles.")
                    Step(icon: "clock.arrow.circlepath", text: "Histórico de chamadas bloqueadas: o iOS não avisa o app.")
                    Step(icon: "message", text: "WhatsApp e SMS ficam de fora.")
                } header: {
                    Text("O que o iPhone não permite")
                } footer: {
                    Text("Para telemarketing, cadastre-se também em naomeperturbe.com.br e peça à operadora "
                        + "o bloqueio do prefixo 0303.")
                }
            }
            .navigationTitle("Como usar")
        }
    }
}

private struct Step: View {
    let icon: String
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: icon).foregroundStyle(.tint)
        }
    }
}
