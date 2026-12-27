import EmporioRules
import SuiteCore
import SuiteUI
import SwiftUI

struct EmporioOptionsForm: View {
    @Binding var options: EmporioRules.Options

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.goal) {
            ForEach(EmporioRules.goals, id: \.self) { goal in
                Text("\(goal == 12 ? "Curta" : goal == 16 ? "Normal" : "Longa") (\(goal) de fama)").tag(goal)
            }
        }
    }
}
