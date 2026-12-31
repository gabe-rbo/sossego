import BuracoRules
import Foundation
import SuiteUI
import SwiftUI

/// As páginas de regras da casa: juntas não caberiam em uma tela pequena.
enum HouseRules: String, CaseIterable {
    case melds = "Jogos", goingOut = "Batida", points = "Pontos"

    var title: String {
        switch self {
        case .melds: "Cartas, jogos e lixo"
        case .goingOut: "Batida e morto"
        case .points: "Quanto vale cada coisa"
        }
    }
}

/// Mesa, nível, duração, variante e, à parte, as regras em que as mesas divergem.
struct BuracoOptionsForm: View {
    @Binding var options: BuracoOptions
    @Binding var houseRules: HouseRules?
    /// As regras que a pessoa guardou, em JSON.
    @AppStorage("buraco.minhasRegras") private var saved = ""

    private var mine: BuracoOptions? { try? JSONDecoder().decode(BuracoOptions.self, from: Data(saved.utf8)) }
    private var isMine: Bool { mine.map { options.hasSameRules(as: $0) } ?? false }

    var body: some View {
        Picker("Mesa", selection: $options.table) {
            ForEach(BuracoOptions.Table.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        LevelPicker($options.level)
        Picker("Partida", selection: $options.target) {
            ForEach(BuracoOptions.Target.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        PresetPicker(selection: $options,
                     presets: (mine.map { [("Minhas regras", $0)] } ?? []) + BuracoOptions.presets,
                     applying: { $0.with(rulesOf: $1) })
        // Em popovers próprios: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras da casa") {
            HStack(spacing: 6) {
                ForEach(HouseRules.allCases, id: \.self) { page in
                    Button("\(page.rawValue)…") { houseRules = page }
                        .popover(isPresented: Binding { houseRules == page } set: { if !$0, houseRules == page { houseRules = nil } },
                                 arrowEdge: .bottom) { rules(page) }
                }
            }
        }
        LabeledContent("") {
            Button(isMine ? "Guardadas em Minhas regras" : "Guardar como minhas regras", action: save)
                .disabled(isMine)
                .help("Guarda estas regras na lista de variantes, no lugar das que estavam guardadas")
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(options) else { return }
        saved = String(decoding: data, as: UTF8.self)
    }

    func rules(_ page: HouseRules) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(page.title).font(.headline)
            Form {
                switch page {
                case .melds: meldRules
                case .goingOut: goingOutRules
                case .points: pointRules
                }
            }
            .formStyle(.columns)
            .fixedSize()
        }
        .padding(16)
    }

    @ViewBuilder private var meldRules: some View {
        Picker("Cartas na mão", selection: $options.handSize) {
            ForEach(BuracoOptions.handSizes, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Curingas do baralho", selection: $options.jokerCount) {
            ForEach(BuracoOptions.jokerCounts, id: \.self) { Text($0 == 0 ? "Nenhum, só o 2" : "\($0)").tag($0) }
        }
        Toggle("O 2 curinga pode virar comum", isOn: $options.twosCanTurnNatural)
        Toggle("Três ou mais 2 formam jogo", isOn: $options.twosFormSets)
        Picker("Trincas", selection: $options.sets) {
            ForEach(BuracoOptions.SetRule.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Picker("Lixo", selection: $options.pile) {
            ForEach(BuracoOptions.Pile.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("A carta do lixo entra em jogo baixado", isOn: $options.pileFitsMelds)
            .disabled(options.pile == .open)
        Toggle("Nesse caso, só junto com outra da mão", isOn: $options.pileNeedsHandCard)
            .disabled(options.pile == .open || !options.pileFitsMelds)
    }

    @ViewBuilder private var goingOutRules: some View {
        Picker("Canastra para bater", selection: $options.goingOut) {
            ForEach(BuracoOptions.GoingOut.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("Bater exige descartar", isOn: $options.mustDiscardToGoOut)
        Picker("Quem não pegou o morto", selection: $options.mortoPenalty) {
            ForEach(BuracoOptions.MortoPenalty.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        Toggle("Morto que sobra vira monte", isOn: $options.mortoBecomesStock)
        Picker("Primeira baixada", selection: $options.openingMinimum) {
            ForEach(BuracoOptions.openingMinimums, id: \.self) {
                Text($0 == 0 ? "Sem mínimo" : "Ao menos \($0) pontos").tag($0)
            }
        }
        Picker("Esse mínimo vale", selection: $options.openingAlways) {
            Text("Da metade da partida em diante").tag(false)
            Text("Desde o começo").tag(true)
        }
        .disabled(options.openingMinimum == 0)
    }

    @ViewBuilder private var pointRules: some View {
        values("Cada 2", BuracoOptions.twoValues, $options.twoPoints)
        values("Curinga do baralho", BuracoOptions.jokerValues, $options.jokerPoints)
            .disabled(options.jokerCount == 0)
        values("Cada ás", BuracoOptions.aceValues, $options.acePoints)
        values("Canastra suja", BuracoOptions.dirtyValues, $options.dirtyPoints)
        values("Canastra limpa", BuracoOptions.cleanValues, $options.cleanPoints)
        Toggle("Limpa de 13 vale 500 e de ás a ás, 1000", isOn: $options.bigCanastras)
        Toggle("As oito cartas de um valor valem 1000", isOn: $options.fullSetIsBig)
            .disabled(options.sets == .none)
        values("Batida", BuracoOptions.goingOutValues, $options.goingOutPoints)
    }

    private func values(_ title: String, _ choices: [Int], _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(choices, id: \.self) { Text("\($0) pontos").tag($0) }
        }
    }
}
