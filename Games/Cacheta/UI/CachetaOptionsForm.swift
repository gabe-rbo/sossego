import CachetaRules
import SuiteUI
import SwiftUI

struct CachetaOptionsForm: View {
    @Binding var options: CachetaOptions

    var body: some View {
        LevelPicker($options.level)
        Picker("Jogadores", selection: $options.players) {
            ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Cada um começa com", selection: $options.lives) {
            ForEach(CachetaOptions.Lives.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options, presets: CachetaOptions.presets, applying: { $0.with(rulesOf: $1) })
        Picker("Curinga", selection: $options.wild) {
            ForEach(CachetaOptions.Wild.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("Coringas do baralho", isOn: $options.jokers)
        Toggle("Trinca pode repetir naipe", isOn: $options.repeatsSuits)
        Toggle("Dá para correr: custa 1, e perder custa 2", isOn: $options.allowsRunning)
        Toggle("Bater fora da vez", isOn: $options.claimsOutOfTurn)
        Toggle("Bater com dez cartas vale 1 a mais", isOn: $options.tenCardsCostTwo)
        Toggle("Curinga descartado vira carta comum", isOn: $options.discardedWildIsPlain)
            .disabled(options.wild == .none)
    }
}
