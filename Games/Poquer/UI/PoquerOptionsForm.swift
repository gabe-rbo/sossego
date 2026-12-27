import PoquerRules
import SuiteUI
import SwiftUI

struct PoquerOptionsForm: View {
    @Binding var options: PoquerOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(PoquerOptions.seatRange, id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        PresetPicker(selection: $options, presets: PoquerOptions.presets, applying: { $0.with(rulesOf: $1) })
        Picker("Apostas", selection: $options.limit) {
            ForEach(PoquerOptions.Limit.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Fichas de cada um", selection: $options.stack) {
            ForEach(PoquerOptions.stackChoices, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Blinds sobem", selection: $options.growth) {
            ForEach(PoquerOptions.growthChoices, id: \.self) { Text($0 == 0 ? "Nunca" : "A cada \($0) mãos").tag($0) }
        }
        Toggle("Ante em toda mão", isOn: $options.hasAnte)
    }
}
