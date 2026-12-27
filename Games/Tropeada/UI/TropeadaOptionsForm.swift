import SuiteCore
import SuiteUI
import SwiftUI
import TropeadaRules

struct TropeadaOptionsForm: View {
    @Binding var options: TropeadaRules.Options
    @State private var showsHouseRules = false

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.mules) {
            ForEach(TropeadaRules.muleCounts, id: \.self) { mules in
                Text("\(mules == 20 ? "Curta" : mules == 30 ? "Normal" : "Longa") (\(mules) mulas)").tag(mules)
            }
        }
        LabeledContent("Regras") {
            Button("Ajustar…") { showsHouseRules = true }
                .popover(isPresented: $showsHouseRules, arrowEdge: .leading) {
                    Toggle("Bônus de \(TropeadaTable.trailBonus) pontos pela maior tropeada", isOn: $options.hasTrailBonus)
                        .padding(16)
                }
        }
    }
}
