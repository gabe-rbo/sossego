import BuracoRules
import SuiteUI
import SwiftUI

/// O que cada lado fez na rodada e o placar acumulado.
struct BuracoScoreSheet: View {
    let state: BuracoRules.State
    let result: BuracoRules.HandResult
    /// `nil` quando a partida acabou.
    let next: (() -> Void)?
    let hide: () -> Void

    private var names: BuracoNames { BuracoNames(state.options) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }.fadesCutLines()
        }
        .frame(maxWidth: 380)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cell)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 5)
        }
    }

    private var content: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text("Rodada \(state.handNumber)").font(.headline)
                Text(ending).font(.callout).foregroundStyle(Theme.quietInk)
            }
            Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 4) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Text(names.team(0)).fontWeight(.semibold)
                    Text(names.team(1)).fontWeight(.semibold)
                }
                row("Cartas na mesa", \.cards)
                row("Canastras", \.canastras)
                row("Batida", \.goingOut)
                row("Morto", \.morto)
                row("Cartas na mão", \.inHand)
                Divider()
                line("Total da rodada", result.teams.map(\.total))
                line("Placar", state.scores).font(.title3.weight(.bold))
            }
            .monospacedDigit()
            if state.options.target != .singleHand {
                Text("A partida vai até \(state.options.target.name).").font(.caption).foregroundStyle(Theme.quietInk)
            }
            HStack(spacing: 8) {
                Button("Ver a mesa", action: hide).buttonStyle(.glass)
                if let next {
                    Button("Próxima rodada", action: next)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }

    private var ending: String {
        guard let seat = result.wentOut else { return "O monte acabou." }
        return seat == 0 ? "Você bateu." : "\(names.seat(seat)) bateu."
    }

    private func row(_ title: String, _ value: KeyPath<BuracoRules.TeamResult, Int>) -> some View {
        line(title, result.teams.map { $0[keyPath: value] })
    }

    private func line(_ title: String, _ values: [Int]) -> some View {
        GridRow {
            Text(title).gridColumnAlignment(.leading)
            Text(tally(values[0]))
            Text(tally(values[1]))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(names.team(0)) \(tally(values[0])), \(names.team(1)) \(tally(values[1]))")
    }
}
