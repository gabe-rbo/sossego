import SuiteUI
import SwiftUI
import VaivemRules

/// O que o ponteiro faz no campo.
enum Tool: Equatable {
    case road, eraser, roundabout, viaduct

    var prompt: String? {
        switch self {
        case .road: nil
        case .eraser: "Arraste sobre as ruas para apagar"
        case .roundabout: "Escolha o cruzamento que vira rotatória"
        case .viaduct: "Arraste de uma rua a outra para erguer o viaduto"
        }
    }
}

/// O que a barra de cima mostra. Ela só é refeita quando um destes valores muda.
struct ScoreValues: Equatable {
    var delivered, coins, seconds, medals, tiles: Int
    var goals: [Int]
    var isEndless: Bool

    init(_ state: VaivemState) {
        (delivered, coins, seconds, medals, tiles) = (state.delivered, state.coins, state.seconds, state.medals, state.tiles)
        goals = state.options.pace.medals
        isEndless = state.options.isEndless
    }
}

/// O que a barra de compras mostra. Só diz se cada compra é possível, e não quantas moedas há: refazer os
/// botões de vidro a cada entrega pesaria.
struct ShopValues: Equatable {
    var spareRoundabouts, spareViaducts: Int
    var prices: [Int]
    var affordable: [Bool]

    init(_ state: VaivemState) {
        (spareRoundabouts, spareViaducts) = (state.spareRoundabouts, state.spareViaducts)
        prices = Purchase.allCases.map(state.price)
        affordable = prices.map { $0 <= state.coins }
    }

    func price(_ item: Purchase) -> Int { prices[item.rawValue] }
    func canPay(_ item: Purchase) -> Bool { affordable[item.rawValue] }
}

/// Entregas, moedas, ladrilhos, tempo e a próxima medalha.
struct TopBar: View, Equatable {
    let values: ScoreValues

    private static let medalNames = ["Bronze", "Prata", "Ouro"]

    var body: some View {
        HStack(spacing: 16) {
            Label("\(tally(values.delivered))", systemImage: "shippingbox.fill")
                .help("Entregas feitas")
                .accessibilityLabel(quantity(values.delivered, "entrega", "entregas"))
            Label("\(tally(values.coins))", systemImage: "centsign.circle.fill")
                .help("Moedas: cada entrega paga uma")
                .accessibilityLabel(quantity(values.coins, "moeda", "moedas"))
            Label("\(tally(values.tiles))", systemImage: "hexagon.fill")
                .foregroundStyle(values.tiles < 4 ? AnyShapeStyle(Theme.error) : AnyShapeStyle(.primary))
                .help("Ladrilhos: cada casa de rua usa um, e cada casa sobre a água usa três")
                .accessibilityLabel(quantity(values.tiles, "ladrilho", "ladrilhos"))
            Label(String(format: "%d:%02d", values.seconds / 60, values.seconds % 60), systemImage: "clock")
                .accessibilityLabel(quantity(values.seconds / 60, "minuto", "minutos") + " e " + quantity(values.seconds % 60, "segundo", "segundos"))
            Spacer(minLength: 4)
            if !values.isEndless { goal }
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
                Capsule().fill(.quaternary).frame(width: 70, height: 6).overlay(alignment: .leading) {
                    Capsule().fill(Theme.done).frame(width: 70 * CGFloat(values.delivered - from) / CGFloat(to - from))
                }
            } else {
                Text("Ouro conquistado").font(.callout).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Ferramentas e compras.
struct ShopBar: View, Equatable {
    let values: ShopValues
    let tool: Tool
    let choose: (Tool) -> Void
    let buyTiles: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values && a.tool == b.tool }

    var body: some View {
        HStack(spacing: 8) {
            button("Rua", "D", "pencil.line", detail: nil, isReady: true, isActive: tool == .road,
                   note: "Arraste para abrir ruas. O botão direito apaga.") { choose(.road) }
            button("Borracha", "B", "eraser.fill", detail: nil, isReady: true, isActive: tool == .eraser,
                   note: "Apaga ruas e devolve os ladrilhos.") { choose(.eraser) }
            Spacer(minLength: 2)
            button("\(VaivemState.pack) ladrilhos", "L", "hexagon.fill", detail: "\(tally(values.price(.tiles)))",
                   isReady: values.canPay(.tiles), isActive: false, note: "Para mais ruas.", action: buyTiles)
            button("Rotatória", "R", "arrow.triangle.2.circlepath", detail: detail(.roundabout, values.spareRoundabouts),
                   isReady: values.spareRoundabouts > 0 || values.canPay(.roundabout), isActive: tool == .roundabout,
                   note: "Vários carros atravessam o cruzamento ao mesmo tempo, sem frear.") { choose(.roundabout) }
            button("Viaduto", "V", "road.lanes", detail: detail(.viaduct, values.spareViaducts),
                   isReady: values.spareViaducts > 0 || values.canPay(.viaduct), isActive: tool == .viaduct,
                   note: "Liga duas ruas em linha reta, no dobro da velocidade, sem cruzar com ninguém.") { choose(.viaduct) }
        }
        .frame(height: 54)
    }

    private func detail(_ item: Purchase, _ stock: Int) -> String { stock > 0 ? "\(stock) grátis" : "\(tally(values.price(item)))" }

    private func button(_ name: String, _ key: String, _ symbol: String, detail: String?, isReady: Bool, isActive: Bool,
                        note: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.body).frame(height: 18)
                Text(name).font(.caption2.weight(.medium))
                if let detail {
                    HStack(spacing: 2) {
                        if !detail.contains("grátis") { Image(systemName: "centsign.circle.fill") }
                        Text(detail)
                    }
                    .font(.caption2.monospacedDigit())
                }
            }
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .frame(width: 68, height: 48)
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.drawn)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
        .overlay { if isActive { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection, lineWidth: 2.5) } }
        .disabled(!isReady)
        .help("\(name) (\(key)): \(note)")
        .accessibilityLabel(detail.map { "\(name), \($0)" + ($0.contains("grátis") ? "" : " moedas") } ?? name)
        .accessibilityHint(note)
        .accessibilityAddTraits(isActive ? .isSelected : [])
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
