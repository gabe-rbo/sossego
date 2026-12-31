import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

struct VeredasOptionsForm: View {
    @Binding var options: VeredasOptions
    /// Guardado para voltar ao mesmo nível depois de passar por "Pessoas neste Mac".
    @State private var lastLevel = ComputerLevel.casual

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(VeredasOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        // Em sala, os lugares são de quem entrar, e o computador fica com os que sobrarem.
        if !RoomCenter.shared.isActive {
            Picker("Adversários", selection: isComputer) {
                Text("Computador").tag(true)
                Text("Pessoas neste Mac").tag(false)
            }
        }
        if options.opponent.level != nil { LevelPicker(level) }
        PresetPicker(selection: $options, presets: [("Completa", .complete), ("Clássica", .classic), ("Leve", .light), ("Rigorosa", .strict)],
                     applying: { $0.with(rulesOf: $1) })
        Picker("Tamanho", selection: $options.length) {
            Text(size(.short)).tag(VeredasOptions.Length.short)
            Text(size(.long)).tag(VeredasOptions.Length.long)
        }
        Picker("Bandeirinhas", selection: $options.flags) {
            ForEach(Array(VeredasOptions.flagRange), id: \.self) { Text("\($0) para cada um").tag($0) }
        }
        Toggle("Rio no começo", isOn: $options.hasRiver)
        Toggle("Beija-flor e jardins", isOn: $options.hasHummingbird)
        Toggle("Mais peças só de mata", isOn: $options.hasExtraWoods)
        Toggle("Campos valem pontos", isOn: $options.scoresMeadows)
        Toggle("Mata de duas peças vale metade", isOn: $options.halvesSmallForests)
        Toggle("O que ficou aberto também pontua", isOn: $options.scoresUnfinished)
    }

    /// Quantas peças saem do saco com as opções escolhidas.
    private func size(_ length: VeredasOptions.Length) -> String {
        var options = options
        options.length = length
        return "\(length == .short ? "Curto" : "Longo"), \(options.tileCount) peças"
    }

    private var isComputer: Binding<Bool> {
        Binding { options.opponent.level != nil } set: { options.opponent = $0 ? .computer(lastLevel) : .person }
    }

    private var level: Binding<ComputerLevel> {
        Binding { options.opponent.level ?? lastLevel } set: {
            lastLevel = $0
            options.opponent = .computer($0)
        }
    }
}
