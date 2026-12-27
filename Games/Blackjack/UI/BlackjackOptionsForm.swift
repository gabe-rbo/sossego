import BlackjackRules
import SuiteUI
import SwiftUI

struct BlackjackOptionsForm: View {
    @Binding var options: BlackjackOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(BlackjackOptions.seatRange.filter { $0 > 1 || !RoomCenter.shared.isActive }, id: \.self) {
                Text($0 == 1 ? "Só você" : "\($0)").tag($0)
            }
        }
        LevelPicker($options.level).disabled(options.players == 1)
        Picker("Partida", selection: $options.rounds) {
            ForEach(BlackjackOptions.roundChoices, id: \.self) { Text("\($0) rodadas").tag($0) }
        }
        PresetPicker(selection: $options, presets: BlackjackOptions.presets, applying: { $0.with(rulesOf: $1) })
        Picker("Baralhos", selection: $options.decks) {
            ForEach(BlackjackOptions.deckChoices, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Blackjack paga", selection: $options.payout) {
            ForEach(BlackjackOptions.Payout.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Dobrar", selection: $options.doubling) {
            ForEach(BlackjackOptions.Doubling.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Um par vira até", selection: $options.maxHands) {
            Text("2 mãos").tag(2)
            Text("4 mãos").tag(4)
        }
        Toggle("Dobrar depois de dividir", isOn: $options.doublesAfterSplit)
        Toggle("Banca pede com 17 e ás valendo 11", isOn: $options.hitsSoft17)
        Toggle("Banca tem carta fechada", isOn: $options.holeCard)
        Toggle("Seguro contra blackjack", isOn: $options.insures)
        Toggle("Desistir por metade", isOn: $options.surrenders)
    }
}
