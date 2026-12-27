import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

struct CanteiroOptionsForm: View {
    @Binding var options: CanteiroRules.Options
    @State private var showsRules = false
    /// Guardado para voltar ao mesmo nível depois de passar por "Pessoas neste Mac".
    @State private var lastLevel: ComputerLevel

    init(options: Binding<CanteiroRules.Options>) {
        _options = options
        _lastLevel = State(initialValue: options.wrappedValue.opponent.level ?? .casual)
    }

    var body: some View {
        Picker("Jeito de jogar", selection: $options.table) {
            ForEach(CanteiroRules.Table.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        // Altura fixa: a janela de opções não muda de tamanho ao trocar.
        Text(summary(options.table))
            .font(.callout)
            .foregroundStyle(Theme.quietInk)
            .lineLimit(2, reservesSpace: true)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 210, alignment: .leading)
        // "Duas pessoas" não serve para quatro lugares, então o seletor é próprio.
        // Em sala, os lugares são de quem entrar, e o computador fica com os que sobrarem.
        if !RoomCenter.shared.isActive {
            Picker("Adversário", selection: isComputer) {
                Text("Computador").tag(true)
                Text("Pessoas neste Mac").tag(false)
            }
        }
        if options.opponent.level != nil { LevelPicker(level) }
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { CanteiroRulesForm(options: $options) }
        }
    }

    private func summary(_ table: CanteiroRules.Table) -> String {
        switch table {
        case .four: "Quatro jardineiros, cada um com a sua cor."
        case .pairs: "Quatro lugares; as cores de cantos opostos somam juntas."
        case .twoColors: "Dois jardineiros, cada um cuidando de duas cores."
        case .small: "Dois jardineiros, uma cor cada, em 14 por 14."
        }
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

struct CanteiroRulesForm: View {
    @Binding var options: CanteiroRules.Options

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Regras").font(.headline)
            Toggle("Bônus por plantar tudo", isOn: $options.countsBonus)
            Text("15 pontos, e mais 5 se a última foi a de um quadrado.")
                .font(.callout)
                .foregroundStyle(Theme.quietInk)
        }
        .fixedSize()
        .padding(16)
    }
}
