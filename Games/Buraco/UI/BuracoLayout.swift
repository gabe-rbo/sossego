import BuracoRules
import CardCore
import CardUI
import SwiftUI

/// Geometria da mesa. De cima para baixo: os outros jogadores, monte, mortos e lixo, os jogos
/// adversários, os do jogador, os botões e a mão. As cartas encolhem até tudo caber.
struct BuracoLayout {
    enum Zone: Hashable {
        case stock, pile
        case meld(Int)
        /// O lugar marcado para um jogo novo e o resto vazio da área do jogador.
        case newMeld
        case free(Int)
    }

    enum Place: Equatable {
        case hand, otherHand(Int), stock, pile, morto
        case meld(team: Int, index: Int)
    }

    struct MeldBox: Identifiable {
        let team: Int
        let index: Int
        let meld: Meld
        let frame: CGRect
        /// A parte à vista do curinga, se o jogo tem um.
        let wildFrame: CGRect?
        var id: Int { team * 100 + index }
    }

    struct Badge: Identifiable {
        let seat: Int
        let stack: CGRect
        let text: CGRect
        var id: Int { seat }
    }

    private(set) var metrics = CardMetrics(width: 36)
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<Zone>] = []
    private(set) var places: [Card: Place] = [:]
    private(set) var melds: [MeldBox] = []
    private(set) var badges: [Badge] = []
    /// Painéis dos jogos de cada lado, já com o título no topo.
    private(set) var areas = [CGRect.zero, CGRect.zero]
    private(set) var stockFrame = CGRect.zero
    private(set) var mortoFrame = CGRect.zero
    private(set) var pileFrame = CGRect.zero
    private(set) var controlsFrame = CGRect.zero
    private(set) var statusFrame = CGRect.zero
    /// A parte à vista de cada carta da mão, na ordem em que aparecem.
    private(set) var handFrames: [(card: Card, frame: CGRect)] = []

    static let headerHeight: CGFloat = 19
    /// A legenda embaixo do monte, dos mortos e do lixo.
    static let captionHeight: CGFloat = 16
    private static let controlsHeight: CGFloat = 30
    private static let statusHeight: CGFloat = 18
    private static let badgeTextWidth: CGFloat = 100

    /// Lugar do monte e dos mortos: com cartas pequenas, quem manda é a largura da etiqueta.
    private static func stockWidth(_ metrics: CardMetrics) -> CGFloat { max(metrics.width + 10, 72) }
    private static func mortoWidth(_ metrics: CardMetrics) -> CGFloat { max(metrics.width * 1.45 + 10, 62) }
    private static func closedPileWidth(_ metrics: CardMetrics) -> CGFloat { max(metrics.width * 1.8, 56) }

    /// Com `hidesPile`, a carta de cima do lixo fechado está em um jogo montado, e a de baixo dela continua escondida.
    init(state: BuracoRules.State, hand: [Card], size: CGSize, hidesPile: Bool = false) {
        let fit = Self.fit(state: state, size: size)
        metrics = fit.metrics
        let width = size.width
        let (cardWidth, height) = (metrics.width, metrics.height)

        // Linhas de cima: os outros jogadores e o meio da mesa.
        var y: CGFloat = 0
        let others = Array(1..<state.options.seatCount)
        var centerX: CGFloat = 0
        if fit.mergesTop {
            for seat in others {
                addBadge(seat, state: state, x: centerX, y: 0, textWidth: Self.badgeTextWidth)
                centerX += fit.badgeWidth + 8
            }
        } else {
            let column = width / CGFloat(others.count)
            for (index, seat) in others.enumerated() {
                addBadge(seat, state: state, x: CGFloat(index) * column, y: 0,
                         textWidth: column - fit.stackWidth - 12)
            }
            y += height + 6
        }
        addCenter(state: state, x: centerX, y: y, width: width, hidesPile: hidesPile)
        y += height + Self.captionHeight + 4

        // Os dois painéis de jogos. A folga vai mais para o do jogador, onde se solta.
        let bottom = size.height - height - 8 - height * 0.1 - Self.statusHeight - Self.controlsHeight
        let pitch = fit.pitch
        let header = Self.headerHeight
        let needs = [1, 0].map { header + CGFloat(fit.rows[$0].count) * pitch }
        let extra = max(0, bottom - y - needs[0] - needs[1] - 6)
        areas[1] = CGRect(x: 0, y: y, width: width, height: needs[0] + extra * 0.45)
        let mineY = areas[1].maxY + 4
        areas[0] = CGRect(x: 0, y: mineY, width: width, height: max(needs[1], bottom - mineY - 2))
        for team in [1, 0] {
            addMelds(state: state, team: team, rows: fit.rows[team], top: areas[team].minY + header,
                     pitch: pitch, width: width, bottom: areas[team].maxY, spacing: fit.spacing)
        }

        controlsFrame = CGRect(x: 0, y: bottom, width: width, height: Self.controlsHeight)
        statusFrame = CGRect(x: 0, y: controlsFrame.maxY, width: width, height: Self.statusHeight)

        // A mão.
        let handY = size.height - height - 8
        let step = hand.count > 1 ? min(cardWidth * 0.72, (width - cardWidth - 4) / CGFloat(hand.count - 1)) : 0
        let left = (width - cardWidth - step * CGFloat(max(0, hand.count - 1))) / 2
        for (index, card) in hand.enumerated() {
            let x = left + CGFloat(index) * step
            add(card, at: CGPoint(x: x, y: handY), faceUp: true, place: .hand)
            handFrames.append((card, CGRect(
                x: x, y: handY, width: index == hand.count - 1 ? cardWidth : step, height: height)))
        }

        assert(placements.count == state.allCards.count && Set(placements.map(\.card)).count == placements.count,
               "Cada carta aparece exatamente uma vez na mesa.")
    }

    private mutating func add(_ card: Card, at origin: CGPoint, faceUp: Bool, place: Place) {
        placements.append(CardPlacement(card, at: origin, isFaceUp: faceUp))
        places[card] = place
    }

    /// Um maço: as cartas quase no mesmo lugar, só com a espessura à vista. Com passos menores que meio
    /// ponto, o VoiceOver lê apenas a de cima. O passo é fixo para uma compra não mexer no maço inteiro.
    private mutating func addStack(_ cards: [Card], x: CGFloat, y: CGFloat, step: CGFloat, place: Place) {
        for (index, card) in cards.enumerated() {
            add(card, at: CGPoint(x: x + CGFloat(index) * step, y: y), faceUp: false, place: place)
        }
    }

    private mutating func addBadge(
        _ seat: Int, state: BuracoRules.State, x: CGFloat, y: CGFloat, textWidth: CGFloat
    ) {
        let stack = CGRect(x: x, y: y, width: metrics.width + 10, height: metrics.height)
        addStack(state.hands[seat], x: x, y: y, step: 0.3, place: .otherHand(seat))
        badges.append(Badge(
            seat: seat, stack: stack,
            text: CGRect(x: stack.maxX + 5, y: y, width: max(40, textWidth), height: metrics.height)))
    }

    private mutating func addCenter(state: BuracoRules.State, x: CGFloat, y: CGFloat, width: CGFloat, hidesPile: Bool) {
        let (cardWidth, height) = (metrics.width, metrics.height)
        stockFrame = CGRect(x: x, y: y, width: Self.stockWidth(metrics), height: height)
        zones.append(CardZone(.stock, frame: stockFrame, symbol: state.stock.isEmpty ? "xmark" : nil, label: "Monte"))
        addStack(state.stock, x: x + (stockFrame.width - cardWidth - 10) / 2, y: y, step: 0.15, place: .stock)

        let mortoX = stockFrame.maxX + 8
        mortoFrame = CGRect(x: mortoX, y: y, width: Self.mortoWidth(metrics), height: height)
        for (index, morto) in state.mortos.enumerated() {
            addStack(morto, x: mortoX + (mortoFrame.width - cardWidth * 1.45 - 10) / 2 + CGFloat(index) * cardWidth * 0.45, y: y, step: 0.3, place: .morto)
        }

        let pileX = mortoFrame.maxX + 10
        let room = width - pileX
        if state.options.pile == .open {
            let step = state.pile.count > 1
                ? min(metrics.openStep, (room - cardWidth) / CGFloat(state.pile.count - 1)) : 0
            for (index, card) in state.pile.enumerated() {
                add(card, at: CGPoint(x: pileX + CGFloat(index) * step, y: y), faceUp: true, place: .pile)
            }
            pileFrame = CGRect(x: pileX, y: y, width: room, height: height)
        } else {
            for (index, card) in state.pile.enumerated() {
                add(card, at: CGPoint(x: pileX + CGFloat(index) * 0.1, y: y),
                    faceUp: index == state.pile.count - 1 && !hidesPile, place: .pile)
            }
            pileFrame = CGRect(x: pileX, y: y, width: min(room, Self.closedPileWidth(metrics)), height: height)
        }
        zones.append(CardZone(.pile, frame: pileFrame, symbol: state.pile.isEmpty ? "trash" : nil, label: "Lixo"))
    }

    private mutating func addMelds(
        state: BuracoRules.State, team: Int, rows: [[Int]], top: CGFloat, pitch: CGFloat, width: CGFloat,
        bottom: CGFloat, spacing: Spacing
    ) {
        let gap = Self.gap(metrics)
        let list = state.melds[team]
        var y = top
        for (row, indices) in rows.enumerated() {
            var x: CGFloat = 4
            for index in indices {
                // Um índice além do fim é o lugar do jogo novo.
                guard list.indices.contains(index) else {
                    zones.append(CardZone(
                        .newMeld, frame: CGRect(x: x, y: y, width: metrics.width, height: metrics.height),
                        symbol: "plus", label: "Baixar um jogo novo"))
                    x += metrics.width + gap
                    continue
                }
                let meld = list[index]
                let offsets = Self.offsets(meld, metrics: metrics, spacing: spacing)
                for (card, offset) in zip(meld.cards, offsets) {
                    add(card, at: CGPoint(x: x + offset, y: y), faceUp: true, place: .meld(team: team, index: index))
                }
                let frame = CGRect(
                    x: x, y: y, width: Self.width(of: meld, metrics: metrics, spacing: spacing), height: metrics.height)
                let wildFrame = meld.wild.flatMap(meld.cards.firstIndex).map { index in
                    let isLast = index == offsets.count - 1
                    return CGRect(x: x + offsets[index], y: y,
                                  width: isLast ? metrics.width : offsets[index + 1] - offsets[index], height: metrics.height)
                }
                melds.append(MeldBox(team: team, index: index, meld: meld, frame: frame, wildFrame: wildFrame))
                if team == 0 {
                    zones.append(CardZone(.meld(index), frame: frame, isOutlined: false, label: "Jogo \(index + 1)"))
                }
                x = frame.maxX + gap
            }
            // Não podem se sobrepor aos jogos: a maior área coberta é que recebe a carta solta.
            if team == 0, width - x > metrics.width * 0.5 {
                zones.append(CardZone(
                    .free(row), frame: CGRect(x: x, y: y, width: width - x, height: metrics.height),
                    isOutlined: false, label: "Área dos seus jogos"))
            }
            y += pitch
        }
        if team == 0, bottom - y > 8 {
            zones.append(CardZone(
                .free(rows.count), frame: CGRect(x: 0, y: y, width: width, height: bottom - y),
                isOutlined: false, label: "Área dos seus jogos"))
        }
    }

    // MARK: Tamanho

    /// Partes da largura de uma carta que separam duas vizinhas.
    struct Spacing {
        var open: CGFloat
        /// Em uma canastra. No mínimo, só a primeira, o curinga e a última ficam à vista.
        var canastra: CGFloat = 0.05
    }

    private struct Fit {
        var metrics: CardMetrics
        var spacing: Spacing
        var rows: [[[Int]]]
        var pitch: CGFloat
        var mergesTop: Bool
        var stackWidth: CGFloat
        var badgeWidth: CGFloat
    }

    private static func gap(_ metrics: CardMetrics) -> CGFloat { max(6, metrics.width * 0.18) }

    static func pillSize(_ metrics: CardMetrics) -> CGFloat { max(10, min(18, metrics.width * 0.2)) }
    /// Com cartas baixas, as duas etiquetas de uma canastra suja cobririam o índice: vira uma só.
    static func stacksPills(_ metrics: CardMetrics) -> Bool { metrics.height >= pillSize(metrics) * 5 }

    /// Onde cada carta de um jogo começa. Uma canastra fica apertada quando falta lugar, mas com a primeira, o curinga e a
    /// última à vista.
    private static func offsets(_ meld: Meld, metrics: CardMetrics, spacing: Spacing) -> [CGFloat] {
        // O menor é menor que a margem do índice, para não sobrarem pedaços de letras nas cartas do meio.
        let middle = metrics.width * (meld.isCanastra ? spacing.canastra : spacing.open)
        var x: CGFloat = 0
        return meld.cards.enumerated().map { index, card in
            defer { x += index == 0 || card == meld.wild ? metrics.width * spacing.open : middle }
            return x
        }
    }

    /// A largura das cartas ou, se for maior, a das etiquetas.
    private static func width(of meld: Meld, metrics: CardMetrics, spacing: Spacing) -> CGFloat {
        let cards = (offsets(meld, metrics: metrics, spacing: spacing).last ?? 0) + metrics.width
        let pill = pillSize(metrics)
        let labels = meld.labels(isStacked: stacksPills(metrics)).map { label in
            CGFloat(label.text.count) * pill * 0.6 + (label.symbol == nil ? 0 : pill + 2) + 12
        }
        return max(cards, labels.max() ?? 0)
    }

    private static func rows(
        of melds: [Meld], withSlot: Bool, metrics: CardMetrics, spacing: Spacing, width: CGFloat
    ) -> [[Int]] {
        var widths = melds.map { Self.width(of: $0, metrics: metrics, spacing: spacing) }
        if withSlot { widths.append(metrics.width) }
        var rows: [[Int]] = [[]]
        var x: CGFloat = 4
        for (index, itemWidth) in widths.enumerated() {
            if x + itemWidth > width - 4, !rows[rows.count - 1].isEmpty {
                rows.append([])
                x = 4
            }
            rows[rows.count - 1].append(index)
            x += itemWidth + gap(metrics)
        }
        return rows
    }

    /// O primeiro passo mostra valor e naipe; o último, só o valor.
    private static let steps: [CGFloat] = [0.48, 0.38, 0.31, 0.25]
    private static let smallest: CGFloat = 26

    /// As maiores cartas com que tudo cabe. Antes de encolher, aperta os jogos, e as canastras primeiro.
    private static func fit(state: BuracoRules.State, size: CGSize) -> Fit {
        var width = max(smallest, min(160, size.width / 9).rounded(.down))
        while true {
            for step in steps {
                let isLast = width <= smallest && step == steps.last
                guard let tight = fit(state: state, size: size, width: width, spacing: Spacing(open: step), isLast: isLast)
                else { continue }
                return opened(tight, state: state, size: size) ?? tight
            }
            width = max(smallest, width - 1)
        }
    }

    /// As canastras abertas, com todas as cartas à vista, mesmo que as cartas fiquem um pouco menores.
    private static func opened(_ tight: Fit, state: BuracoRules.State, size: CGSize) -> Fit? {
        guard state.melds.joined().contains(where: \.isCanastra) else { return nil }
        var width = tight.metrics.width
        // Com cartas grandes, ver a canastra inteira vale mais que o tamanho.
        let floor = max(smallest, min(92, tight.metrics.width * 0.88))
        while width >= floor {
            for step in steps where step <= tight.spacing.open {
                let spacing = Spacing(open: step, canastra: step)
                if let fit = fit(state: state, size: size, width: width, spacing: spacing, isLast: false) { return fit }
            }
            width -= 1
        }
        return nil
    }

    /// A mesa com cartas desta largura, ou `nil` se ela não cabe. Com `isLast`, dá sempre um jeito.
    private static func fit(
        state: BuracoRules.State, size: CGSize, width: CGFloat, spacing: Spacing, isLast: Bool
    ) -> Fit? {
        let metrics = CardMetrics(width: width)
        let stackWidth = metrics.width + 10
        let badgeWidth = stackWidth + 5 + badgeTextWidth
        let others = CGFloat(state.options.seatCount - 1)
        // Os outros jogadores sobem para a linha do monte quando o lixo ainda tem lugar.
        let center = stockWidth(metrics) + 8 + mortoWidth(metrics) + 10
        let pileRoom = state.options.pile == .open ? metrics.width * 6 : closedPileWidth(metrics)
        let mergesTop = others * (badgeWidth + 8) + center + pileRoom <= size.width
        let rows = [0, 1].map {
            Self.rows(of: state.melds[$0], withSlot: $0 == 0, metrics: metrics, spacing: spacing, width: size.width)
        }
        let count = CGFloat(rows[0].count + rows[1].count)
        let top = (mergesTop ? 1 : 2) * (metrics.height + 6) + captionHeight - 2
        let below = 6 + controlsHeight + statusHeight + metrics.height * 1.1 + 8
        let fixed = top + 2 * headerHeight + below
        var pitch = metrics.height + 4
        if fixed + count * pitch > size.height {
            guard isLast else { return nil }
            // No último caso, as linhas de jogos se encavalam um pouco.
            pitch = max(metrics.height * 0.5, (size.height - fixed) / count)
        }
        return Fit(metrics: metrics, spacing: spacing, rows: rows, pitch: pitch, mergesTop: mergesTop,
                   stackWidth: stackWidth, badgeWidth: badgeWidth)
    }
}
