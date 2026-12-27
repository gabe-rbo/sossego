import BuracoRules
import SuiteUI
import SwiftUI

/// Mesa, nível, duração, variante e, à parte, as regras em que as mesas divergem.
struct BuracoOptionsForm: View {
    @Binding var options: BuracoOptions
    @Binding var showsHouseRules: Bool

    var body: some View {
        Picker("Mesa", selection: $options.table) {
            ForEach(BuracoOptions.Table.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.target) {
            ForEach(BuracoOptions.Target.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options, presets: BuracoOptions.presets,
                     applying: { $0.with(rulesOf: $1) })
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras da casa") {
            Button("Ajustar…") { showsHouseRules = true }
                .popover(isPresented: $showsHouseRules, arrowEdge: .leading) { houseRules }
        }
    }

    private var houseRules: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras da casa").font(.headline)
            Form {
                Picker("Trincas", selection: $options.sets) {
                    ForEach(BuracoOptions.SetRule.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Lixo", selection: $options.pile) {
                    ForEach(BuracoOptions.Pile.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Canastra para bater", selection: $options.goingOut) {
                    ForEach(BuracoOptions.GoingOut.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Coringas", selection: $options.jokers) {
                    ForEach(BuracoOptions.Jokers.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Cada 2 vale", selection: $options.twoPoints) {
                    ForEach([10, 20], id: \.self) { Text("\($0) pontos").tag($0) }
                }
                Picker("Batida vale", selection: $options.goingOutPoints) {
                    ForEach([100, 50], id: \.self) { Text("\($0) pontos").tag($0) }
                }
                Toggle("A carta do lixo entra em jogo baixado", isOn: $options.pileFitsMelds)
                    .disabled(options.pile == .open)
                Toggle("Bater exige descartar", isOn: $options.mustDiscardToGoOut)
                Toggle("O 2 curinga pode virar comum", isOn: $options.twosCanTurnNatural)
                Toggle("Canastras de 500 e 1000", isOn: $options.bigCanastras)
                Toggle("Sem morto perde 100", isOn: $options.mortoPenalty)
                Toggle("Primeira baixada de 75 na 2ª metade", isOn: $options.vulnerable)
                    .disabled(options.target == .singleHand)
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }
}
