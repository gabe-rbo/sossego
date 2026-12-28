import BondesRules
import SuiteUI
import SwiftUI

/// Compra que ainda precisa de um lugar.
enum Aim: Equatable {
    case tram, trailer, shelter

    var prompt: String {
        switch self {
        case .tram: "Escolha a linha que recebe o bonde"
        case .trailer: "Escolha a linha que recebe o reboque"
        case .shelter: "Escolha o ponto que ganha o abrigo"
        }
    }
}

/// O que a barra de cima mostra. Ela só é refeita quando um destes valores muda.
struct ScoreValues: Equatable {
    var delivered, coins, seconds, medals: Int
    var goals: [Int]
    var isEndless: Bool
    var line: ShopValues.LineValue?

    init(_ state: BondesState, selection: Int?) {
        delivered = state.delivered
        coins = state.coins
        seconds = state.seconds
        medals = state.medals
        goals = state.options.pace.medals
        isEndless = state.options.isEndless
        line = selection.flatMap { state.lines.indices.contains($0) ? .init(state, $0) : nil }
    }
}

/// O que a barra de compras mostra. Só diz se cada compra é possível, e não quantas passagens há: refazer os
/// botões de vidro a cada passageiro entregue pesaria.
struct ShopValues: Equatable {
    struct LineValue: Equatable {
        var isDrawn: Bool
        var isLoop: Bool
        var trams: Int
        var trailers: Int

        init(_ state: BondesState, _ number: Int) {
            isDrawn = state.lines[number].isDrawn
            isLoop = state.lines[number].isLoop
            trams = state.trams(on: number)
            trailers = state.trailers(on: number)
        }
    }

    var lines: [LineValue]
    var spareTrams, spareTrailers, freeBridges, bridges: Int
    var prices: [Int]
    var affordable: [Bool]

    init(_ state: BondesState) {
        lines = state.lines.indices.map { LineValue(state, $0) }
        spareTrams = state.spareTrams
        spareTrailers = state.spareTrailers
        bridges = state.bridges
        freeBridges = state.bridges - state.bridgesNeeded()
        prices = Purchase.allCases.map(state.price)
        affordable = prices.map { $0 <= state.coins }
    }

    func price(_ item: Purchase) -> Int { prices[item.rawValue] }
    func canPay(_ item: Purchase) -> Bool { affordable[item.rawValue] }
}

/// Passageiros, passagens, tempo e a linha escolhida.
struct TopBar: View, Equatable {
    let values: ScoreValues
    let selection: Int?
    let openLoop: () -> Void
    let retire: () -> Void
    let erase: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values && a.selection == b.selection }

    private static let medalNames = ["Bronze", "Prata", "Ouro"]

    var body: some View {
        HStack(spacing: 16) {
            Label("\(tally(values.delivered))", systemImage: "figure.walk")
                .help("Passageiros que chegaram")
                .accessibilityLabel(quantity(values.delivered, "passageiro entregue", "passageiros entregues"))
            Label("\(tally(values.coins))", systemImage: "ticket.fill")
                .help("Passagens: cada passageiro que chega paga uma")
                .accessibilityLabel("\(tally(values.coins)) passagens")
            Label(String(format: "%d:%02d", values.seconds / 60, values.seconds % 60), systemImage: "clock")
                .accessibilityLabel(quantity(values.seconds / 60, "minuto", "minutos") + " e " + quantity(values.seconds % 60, "segundo", "segundos"))
            Spacer(minLength: 4)
            if let selection, let line = values.line { lineTools(selection, line) } else if !values.isEndless { goal }
        }
        .font(.headline.monospacedDigit())
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .frame(height: 32)
    }

    private var goal: some View {
        HStack(spacing: 8) {
            if values.medals < 3 {
                let from = values.medals == 0 ? 0 : values.goals[values.medals - 1], to = values.goals[values.medals]
                Text("\(Self.medalNames[values.medals]) em \(tally(to))").font(.callout).foregroundStyle(Theme.quietInk)
                Capsule().fill(.quaternary).frame(width: 80, height: 6).overlay(alignment: .leading) {
                    Capsule().fill(Theme.done).frame(width: 80 * CGFloat(values.delivered - from) / CGFloat(to - from))
                }
            } else {
                Text("Ouro conquistado").font(.callout).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func lineTools(_ number: Int, _ line: ShopValues.LineValue) -> some View {
        HStack(spacing: 8) {
            Circle().fill(Palette.line(number)).frame(width: 12, height: 12)
            Text(line.isDrawn ? count(line.trams, "bonde", "bondes") + (line.trailers > 0 ? " · " + count(line.trailers, "reboque", "reboques") : "")
                : "Linha \(number + 1): arraste entre dois pontos")
                .font(.callout)
            if line.isLoop {
                symbolButton("Abrir o círculo", "scissors", action: openLoop)
                    .help("Abrir o círculo, para prolongar a linha pelas pontas")
            }
            symbolButton("Recolher bonde", "minus", action: retire)
                .help("Devolver um bonde à garagem (Menos)")
                .disabled(line.trams == 0)
            symbolButton("Apagar linha", "trash", action: erase)
                .help("Apagar a linha (Apagar)")
                .disabled(!line.isDrawn)
        }
        .controlSize(.small)
    }

    /// O símbolo dentro de um texto dá a mesma altura a todos os botões: sozinho, o de menos fica bem mais baixo.
    private func symbolButton(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(Image(systemName: symbol)) }
            .accessibilityLabel(name)
    }

    private func count(_ number: Int, _ one: String, _ many: String) -> String { "\(tally(number)) \(number == 1 ? one : many)" }
}

/// Linhas e compras.
struct ShopBar: View, Equatable {
    let values: ShopValues
    let selection: Int?
    let aim: Aim?
    let select: (Int) -> Void
    let buyLine: () -> Void
    let buy: (Purchase) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.values == b.values && a.selection == b.selection && a.aim == b.aim
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(values.lines.indices, id: \.self, content: chip)
            if values.lines.count < BondesState.maxLines { newLine }
            Spacer(minLength: 2)
            item(.tram, "Bonde", "B", "tram.fill", stock: values.spareTrams, isActive: aim == .tram,
                 note: "Mais um bonde em uma linha.")
            item(.trailer, "Reboque", "R", "link", stock: values.spareTrailers, isActive: aim == .trailer,
                 note: "Mais seis lugares em um bonde.")
            item(.shelter, "Abrigo", "A", "house.lodge.fill", stock: 0, isActive: aim == .shelter,
                 note: "O ponto passa a aguentar 12 pessoas.")
            item(.bridge, "Ponte", "O", "water.waves", stock: 0, isActive: false,
                 note: "Livres: \(values.freeBridges) de \(values.bridges). Um trecho sobre a água usa uma ponte, dividida por todas as linhas.",
                 badge: "\(values.freeBridges)")
        }
        .frame(height: 54)
    }

    private func chip(_ number: Int) -> some View {
        let line = values.lines[number], isSelected = selection == number, color = Palette.line(number)
        return Button { select(number) } label: {
            ZStack {
                if line.isDrawn { Circle().fill(color) } else {
                    Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 2.5, dash: [5, 3]))
                }
                Text("\(number + 1)").font(.system(.body, design: .rounded).weight(.bold))
                    .foregroundStyle(line.isDrawn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            }
            .frame(width: 27, height: 27)
            .padding(2.5)
            .overlay { if isSelected || aim == .tram || aim == .trailer { Circle().strokeBorder(.primary, lineWidth: 2) } }
            .overlay(alignment: .bottomTrailing) {
                if line.isDrawn, line.trams == 0 {
                    Image(systemName: "exclamationmark.circle.fill").font(.caption).foregroundStyle(.white, Theme.error)
                }
            }
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(line.isDrawn ? "Linha \(number + 1) (\(number + 1))" : "Linha \(number + 1), ainda não usada")
        .accessibilityLabel("Linha \(number + 1), " + (line.isDrawn ? quantity(line.trams, "bonde", "bondes") : "não usada"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var newLine: some View {
        Button(action: buyLine) {
            VStack(spacing: 0) {
                Image(systemName: "plus").font(.body.weight(.semibold))
                Text("\(tally(values.price(.line)))").font(.caption2.monospacedDigit())
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 33, height: 36)
            .contentShape(.circle)
        }
        .buttonStyle(.drawn)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(!values.canPay(.line))
        .help("Nova linha (L), por \(tally(values.price(.line))) passagens")
        .accessibilityLabel("Nova linha, \(tally(values.price(.line))) passagens")
    }

    private func item(_ item: Purchase, _ name: String, _ key: String, _ symbol: String, stock: Int, isActive: Bool,
                      note: String, badge: String? = nil) -> some View {
        let isReady = stock > 0 || values.canPay(item)
        return Button { buy(item) } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.body).frame(height: 18)
                Text(name).font(.caption2.weight(.medium))
                Text(stock > 0 ? "\(stock) grátis" : "\(tally(values.price(item)))").font(.caption2.monospacedDigit())
            }
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .frame(width: 51, height: 48)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge).font(.caption2.weight(.bold).monospacedDigit()).padding(.horizontal, 5).background(.quaternary, in: .capsule)
                }
            }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.drawn)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
        .overlay { if isActive { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection, lineWidth: 2.5) } }
        .disabled(!isReady)
        .help("\(name) (\(key)): \(note)")
        .accessibilityLabel(stock > 0 ? "\(name), \(stock) na garagem" : "\(name), \(tally(values.price(item))) passagens")
        .accessibilityHint(note)
    }
}

/// Aviso curto sobre o campo.
struct HintView: View, Equatable {
    static let height: CGFloat = 18

    let text: String?

    var body: some View {
        // A linha existe mesmo sem aviso, para o mapa não mudar de tamanho.
        Text(text ?? " ")
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
            .accessibilityHidden(text == nil)
    }
}
