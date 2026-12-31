import DominoRules
import SuiteUI
import SwiftUI

/// Mesa, nível, duração, variante e, à parte, as regras em que as mesas divergem.
struct DominoOptionsForm: View {
    @Binding var options: DominoOptions
    @State private var showsHouseRules = false

    private static let presets: [(name: String, options: DominoOptions)] = [
        ("Pela batida", DominoOptions()),
        ("Pela soma", DominoOptions(scoring: .pips, opener: .highestDouble, blockedCount: .team, blockedTie: .nobody)),
        ("Pontas de cinco em cinco", DominoOptions(scoring: .ends, redeals: true)),
    ]

    var body: some View {
        Picker("Mesa", selection: $options.table) {
            ForEach(DominoOptions.Table.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        LevelPicker($options.level)
        Picker("Duração", selection: $options.length) {
            ForEach(DominoOptions.Length.allCases, id: \.self) { length in
                Text("\(Self.name(length)) (\(points(DominoOptions.target(options.scoring, length))))").tag(length)
            }
        }
        PresetPicker(selection: $options, presets: Self.presets, applying: Self.applying)
        LabeledContent("Regras da casa") {
            Button("Ajustar…") { showsHouseRules = true }
                .popover(isPresented: $showsHouseRules, arrowEdge: .leading) { DominoHouseRules(options: $options) }
        }
    }

    /// Mesa, nível e duração não são da variante.
    private static func applying(_ current: DominoOptions, _ preset: DominoOptions) -> DominoOptions {
        var options = preset
        options.table = current.table
        options.level = current.level
        options.length = current.length
        return options
    }

    private static func name(_ length: DominoOptions.Length) -> String {
        switch length {
        case .short: "Curta"
        case .normal: "Normal"
        case .long: "Longa"
        }
    }
}

struct DominoHouseRules: View {
    @Binding var options: DominoOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras da casa").font(.headline)
            Form {
                Picker("Pontuação", selection: $options.scoring) {
                    ForEach(DominoOptions.Scoring.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Sem peça que sirva", selection: $options.stock) {
                    ForEach(DominoOptions.Stock.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(options.table != .duel)
                .help("Só há monte no um contra um.")
                Picker("Abre a rodada seguinte", selection: $options.opener) {
                    ForEach(DominoOptions.Opener.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Jogo trancado", selection: $options.blockedCount) {
                    ForEach(DominoOptions.BlockedCount.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(options.table != .pairs)
                .help("Só vale em duplas.")
                Picker("Empate no trancado", selection: $options.blockedTie) {
                    ForEach(DominoOptions.BlockedTie.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Mão com cinco carroças: dá de novo", isOn: $options.redeals)
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }
}
