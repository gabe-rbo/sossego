import SuiteUI
import SwiftUI
import TrucoRules

/// Mesa, nível, variante e, à parte, as regras em que as mesas divergem.
struct TrucoOptionsForm: View {
    @Binding var options: TrucoOptions
    @Binding var showsHouseRules: Bool

    var body: some View {
        Picker("Mesa", selection: $options.table) {
            ForEach(TrucoOptions.Table.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        LevelPicker($options.level)
        Picker("Duração", selection: $options.length) {
            ForEach(TrucoOptions.Length.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options, presets: TrucoOptions.presets, applying: { $0.with(rulesOf: $1) })
        LabeledContent("Regras da casa") {
            Button("Ajustar…") { showsHouseRules = true }
                .popover(isPresented: $showsHouseRules, arrowEdge: .leading) { houseRules }
        }
    }

    private var houseRules: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras da casa").font(.headline)
            Form {
                Picker("Valor da mão", selection: $options.ladder) {
                    ForEach(TrucoOptions.Ladder.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Manilhas", selection: $options.manilhas) {
                    ForEach(TrucoOptions.Manilhas.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Baralho", selection: $options.deck) {
                    ForEach(TrucoOptions.Deck.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Três e meio: um coringa entre o três e as manilhas", isOn: $options.threeAndHalf)
                    .disabled(options.manilhas == .vira)
                Picker("Depois de empate, abre", selection: $options.tieLead) {
                    ForEach(TrucoOptions.TieLead.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Três empates", selection: $options.allTied) {
                    ForEach(TrucoOptions.AllTied.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Carta coberta da 2ª vaza em diante", isOn: $options.allowsCovered)
                Toggle("\(options.specialName): decide se joga, e ninguém truca", isOn: $options.hasSpecialHand)
                Toggle("Ver as cartas do parceiro na \(options.specialName.lowercased())", isOn: $options.showsPartner)
                    .disabled(options.table == .duel || !options.hasSpecialHand)
                Toggle("Mão de ferro às cegas", isOn: $options.isIronBlind)
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }
}
