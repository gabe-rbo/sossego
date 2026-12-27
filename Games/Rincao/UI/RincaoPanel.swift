import RincaoRules
import SuiteUI
import SwiftUI

/// Quem está no vale e o que aconteceu.
struct RincaoPanel: View {
    let view: RincaoRules.Observation
    /// Os pontos de cada um com as cartas que estavam escondidas, quando a partida acaba.
    let finalPoints: [Int]?

    @AppStorage("rincao-conta-bens") private var countsGoods = true
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var height: CGFloat = 0

    private var table: RincaoTable { view.table }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 4) {
                ForEach(table.seats, id: \.self) { seat in
                    // No fim, a mão de cada um não importa mais, e o espaço fica para os acontecimentos.
                    PlayerRow(view: view, seat: seat, finalPoints: finalPoints?[seat],
                              countsGoods: countsGoods && seat != view.seat && finalPoints == nil)
                }
            }
            HStack {
                Text("Acontecimentos").font(.caption.weight(.semibold)).foregroundStyle(Theme.quietInk)
                Spacer()
                Button(countsGoods ? "Esconder o que cada um deve ter" : "Mostrar o que cada um deve ter",
                       systemImage: countsGoods ? "eye" : "eye.slash") { countsGoods.toggle() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(countsGoods ? "Esconder o que cada um deve ter" : "Mostrar o que cada um deve ter")
            }
            news
        }
    }

    private var news: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.id) { line in
                    Text(line.text)
                        .font(.callout)
                        .foregroundStyle(line.isRoll ? Color.primary : Theme.quietInk)
                        .fontWeight(line.isRoll ? .medium : .regular)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        .task(id: [CGFloat(table.newsCount), height]) {
            position.scrollTo(edge: .bottom)
            // De novo depois que o aviso de fim de partida termina de empurrar a mesa.
            try? await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled { position.scrollTo(edge: .bottom) }
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity)
    }

    private var lines: [(id: Int, text: String, isRoll: Bool)] {
        let first = table.newsCount - table.news.count
        // O bem do último furto só vale para o acontecimento mais novo desse tipo.
        let latest = table.news.lastIndex { if case .stole = $0 { true } else { false } }
        return table.news.enumerated().compactMap { index, event in
            guard let text = RincaoText.line(event, theft: index == latest ? view.lastTheft : nil) else { return nil }
            let isRoll = if case .rolled = event { true } else { false }
            return (first + index, text, isRoll)
        }
    }
}

private struct PlayerRow: View {
    let view: RincaoRules.Observation
    let seat: Int
    let finalPoints: Int?
    let countsGoods: Bool

    private var table: RincaoTable { view.table }
    private var hidden: Int { seat == view.seat && finalPoints == nil ? view.cards[.feast] : 0 }
    private var points: Int { finalPoints ?? table.points(seat) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                PlayerBadge(seat: seat)
                Text(RincaoText.name(seat)).font(.callout.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if hidden > 0 { Text("+\(hidden)").font(.caption.weight(.semibold)).foregroundStyle(Theme.quietInk).help("Festas, que só você vê") }
                Text("\(points)").font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
            }
            HStack(spacing: 9) {
                fact("square.stack.fill", table.handSizes[seat], "Bens na mão",
                     isAlert: table.options.handLimit > 0 && table.handSizes[seat] > table.options.handLimit)
                fact("shippingbox.fill", table.cardCounts[seat], "Cartas do baú")
                fact(RincaoStyle.symbol(.sieve), table.sieves[seat], "Peneiras jogadas", isTitle: table.sieveHolder == seat)
                fact("road.lanes", table.roadLengths[seat], "Maior estrada", isTitle: table.longRoadHolder == seat)
            }
            if countsGoods, table.handSizes[seat] > 0 {
                let goods = view.expected(of: seat)
                HStack(spacing: 4) {
                    if goods.isEmpty { Text("mão incerta").font(.caption).foregroundStyle(Theme.quietInk) } else { GoodsRow(goods: goods, size: 14) }
                }
                .font(.caption)
                .opacity(0.72)
                .help("O que \(RincaoText.name(seat)) deve ter, pelo que todos viram")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RincaoStyle.panel, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isDeciding ? Theme.selection : Theme.line.opacity(0.6), lineWidth: isDeciding ? 2 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }

    private var isDeciding: Bool { table.decider == seat }

    private func fact(_ symbol: String, _ count: Int, _ meaning: String, isTitle: Bool = false, isAlert: Bool = false) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 10))
            Text("\(count)").font(.caption.weight(isTitle || isAlert ? .bold : .medium).monospacedDigit())
        }
        .foregroundStyle(isAlert ? AnyShapeStyle(Theme.error) : isTitle ? AnyShapeStyle(RincaoStyle.ink) : AnyShapeStyle(Theme.quietInk))
        .padding(.horizontal, isTitle ? 5 : 0)
        .padding(.vertical, 1)
        .background { if isTitle { Capsule().fill(Color(light: 0xF6CF57, dark: 0xE9BF45)) } }
        .help(meaning + (isTitle ? ": vale 2 pontos" : isAlert ? ": perde metade se sair 7" : ""))
    }

    private var description: String {
        var text = "\(RincaoText.name(seat)), \(RincaoText.points(points)), \(quantity(table.handSizes[seat], "bem", "bens")), \(quantity(table.cardCounts[seat], "carta", "cartas")), "
            + "\(quantity(table.sieves[seat], "peneira", "peneiras")), estrada de \(table.roadLengths[seat])"
        if table.longRoadHolder == seat { text += ", maior estrada" }
        if table.sieveHolder == seat { text += ", mais peneiras" }
        if countsGoods, table.handSizes[seat] > 0 { text += ". Deve ter \(RincaoText.list(view.expected(of: seat)))" }
        return text
    }
}

/// Os dois dados do último lançamento.
struct DiceView: View, Equatable {
    let dice: [Int]

    var body: some View {
        Canvas { context, size in
            let side = size.height
            for (index, value) in dice.enumerated() {
                let frame = CGRect(x: CGFloat(index) * side * 1.18, y: 0, width: side, height: side).insetBy(dx: 1, dy: 1)
                let face = Path(roundedRect: frame, cornerRadius: side * 0.22)
                context.fill(face, with: .color(RincaoStyle.paper))
                context.stroke(face, with: .color(RincaoStyle.ink.opacity(0.6)), lineWidth: 1)
                let spots: [(Double, Double)] = switch value {
                case 1: [(0, 0)]
                case 2: [(-1, -1), (1, 1)]
                case 3: [(-1, -1), (0, 0), (1, 1)]
                case 4: [(-1, -1), (1, -1), (-1, 1), (1, 1)]
                case 5: [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)]
                default: [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)]
                }
                for (x, y) in spots {
                    let center = CGPoint(x: frame.midX + x * side * 0.24, y: frame.midY + y * side * 0.24), radius = side * 0.085
                    context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)),
                                 with: .color(RincaoStyle.ink))
                }
            }
        }
        .frame(width: 34 * 2.18, height: 34)
        .accessibilityElement()
        .accessibilityLabel("Dados: \(dice.map(String.init).joined(separator: " e "))")
    }
}
