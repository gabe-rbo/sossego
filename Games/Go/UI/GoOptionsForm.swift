import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

struct GoOptionsForm: View {
    @Binding var options: GoRules.Options
    @State private var showsRules = false

    /// No tabuleiro menor cabem menos pedras de vantagem.
    var side: Binding<Int> {
        Binding { options.side } set: {
            // Uma escrita só, para as opções nunca ficarem inválidas.
            var next = options
            next.side = $0
            next.handicap = min(next.handicap, GoRules.maxHandicap(side: $0))
            options = next
        }
    }

    var body: some View {
        Picker("Tabuleiro", selection: side) {
            ForEach(GoRules.sides, id: \.self) { Text("\($0) por \($0)").tag($0) }
        }
        OpponentPicker($options.opponent)
        if options.opponent.level != nil {
            Picker("Suas pedras", selection: $options.humanColor) {
                ForEach(GoRules.ColorChoice.allCases, id: \.self) { Text($0.name).tag($0) }
            }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { GoRulesForm(options: $options) }
        }
    }
}

struct GoRulesForm: View {
    @Binding var options: GoRules.Options

    /// Com vantagem vale sempre meio ponto; o komi escolhido volta quando ela sai.
    private var komi: Binding<Int> {
        Binding { options.handicap > 0 ? 1 : options.komi } set: { options.komi = $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Form {
                Picker("Komi", selection: komi) {
                    ForEach(GoRules.komis, id: \.self) { Text(GoText.number($0)).tag($0) }
                }
                .disabled(options.handicap > 0)
                Picker("Pedras de vantagem", selection: $options.handicap) {
                    Text("Nenhuma").tag(0)
                    ForEach(2...GoRules.maxHandicap(side: options.side), id: \.self) { Text("\($0)").tag($0) }
                }
            }
            .formStyle(.columns)
            Text("Komi são os pontos das brancas por jogarem depois. Com vantagem, as pretas começam com pedras no tabuleiro, as brancas jogam primeiro e o komi é de meio ponto.")
                .font(.callout)
                .foregroundStyle(Theme.quietInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 270)
        .padding(16)
    }
}
