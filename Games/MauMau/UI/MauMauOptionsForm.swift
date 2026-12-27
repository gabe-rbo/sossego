import MauMauRules
import SuiteUI
import SwiftUI

struct MauMauOptionsForm: View {
    @Binding var options: MauMauOptions

    var body: some View {
        LevelPicker($options.level)
        Picker("Jogadores", selection: $options.players) {
            ForEach(MauMauOptions.seatRange, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Partida", selection: $options.length) {
            ForEach(MauMauOptions.Length.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options, presets: MauMauOptions.presets, applying: { $0.with(rulesOf: $1) })
        Picker("Cartas para cada um", selection: $options.handSize) {
            ForEach(MauMauOptions.handSizes, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Sem jogada, compra", selection: $options.draw) {
            ForEach(MauMauOptions.Draw.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("Curingas fazem comprar 5", isOn: $options.jokers)
        Toggle("Responder a um 7 com outro", isOn: $options.stacks)
        Toggle("Nove faz o anterior comprar 1", isOn: $options.nines)
        Toggle("Esquecer o aviso custa 2 cartas", isOn: $options.announces)
        Toggle("Bater com carta de efeito", isOn: $options.endsOnSpecial)
    }
}
