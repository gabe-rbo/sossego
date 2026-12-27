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
                Picker("Depois de empate, abre", selection: $options.tieLead) {
                    ForEach(TrucoOptions.TieLead.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Três empates", selection: $options.allTied) {
                    ForEach(TrucoOptions.AllTied.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Carta coberta da 2ª vaza em diante", isOn: $options.allowsCovered)
                Toggle("Ver as cartas do parceiro na \(options.specialScore == 10 ? "mão de dez" : "mão de onze")",
                       isOn: $options.showsPartner)
                    .disabled(options.table == .duel)
                Toggle("Mão de ferro às cegas", isOn: $options.isIronBlind)
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }
}
