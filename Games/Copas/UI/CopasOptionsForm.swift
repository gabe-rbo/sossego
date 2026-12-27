import CopasRules
import SuiteUI
import SwiftUI

struct CopasOptionsForm: View {
    @Binding var options: CopasOptions

    var body: some View {
        LevelPicker($options.level)
        Picker("Partida", selection: $options.target) {
            ForEach(CopasOptions.Target.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options, presets: CopasOptions.presets, applying: { $0.with(rulesOf: $1) })
        Toggle("Passar três cartas", isOn: $options.passes)
        Toggle("Valete de ouros desconta 10", isOn: $options.jackOfDiamonds)
        Toggle("Pontos já na primeira vaza", isOn: $options.pointsOnFirstTrick)
        Toggle("Dama de espadas abre as copas", isOn: $options.queenBreaksHearts)
        Picker("Acertar a lua", selection: $options.moon) {
            ForEach(CopasOptions.Moon.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}
