import BatalhaNavalRules
import SuiteCore
import SuiteUI
import SwiftUI

struct BatalhaNavalOptionsForm: View {
    @Binding var options: BatalhaNavalOptions
    @State private var showsRules = false

    private static let presets: [(name: String, options: BatalhaNavalOptions)] = [
        ("Clássica", BatalhaNavalOptions()),
        ("Salva", BatalhaNavalOptions(shots: .perShip, allowsTouching: true)),
        ("Caneta e papel", BatalhaNavalOptions(fleet: .small, shots: .untilMiss)),
    ]

    var body: some View {
        LevelPicker($options.level)
        PresetPicker(selection: $options, presets: Self.presets, applying: { current, preset in
            var next = preset
            next.level = current.level
            return next
        })
        Picker("Frota", selection: $options.fleet) {
            ForEach(BatalhaNavalOptions.Fleet.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        // Fora do menu, em uma linha só: a janela de opções não cresce depois de aberta.
        LabeledContent("Tamanhos") {
            Text(options.fleet.lengths.map(String.init).joined(separator: " "))
                .monospacedDigit().foregroundStyle(Theme.quietInk)
                .accessibilityLabel(options.fleet.lengths.map(String.init).joined(separator: ", "))
        }
        Picker("Tiros", selection: $options.shots) {
            ForEach(BatalhaNavalOptions.Shots.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { BatalhaNavalRulesForm(options: $options) }
        }
    }
}

struct BatalhaNavalRulesForm: View {
    @Binding var options: BatalhaNavalOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Toggle("Navios podem se encostar", isOn: $options.allowsTouching)
            Toggle("Avisar quando um navio afunda", isOn: $options.announcesSunk)
        }
        .fixedSize()
        .padding(16)
    }
}
