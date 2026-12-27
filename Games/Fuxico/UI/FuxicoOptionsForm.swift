import FuxicoRules
import SuiteCore
import SuiteUI
import SwiftUI

struct FuxicoOptionsForm: View {
    @Binding var options: FuxicoRules.Options

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.goal) {
            Text("Normal (uma fileira)").tag(1)
            Text("Longa (duas fileiras)").tag(2)
        }
    }
}
