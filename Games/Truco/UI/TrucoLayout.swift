import CardCore
import CardUI
import SwiftUI
import TrucoRules

/// Geometria da mesa. Cada jogador tem na frente as cartas que já jogou, na ordem das vazas; assim a mão
/// inteira fica à vista e nenhuma vaza some antes de ser lida.
struct TrucoLayout {
    enum Zone: Hashable { case table }

    struct Played: Identifiable {
        let card: Card
        let frame: CGRect
        let isCovered: Bool
        /// É desta vaza, e não de uma anterior.
        let isCurrent: Bool
        let isWinning: Bool
        /// Quanto a carta seguinte deixa à vista.
        let visibleWidth: CGFloat
        var id: Int { card.id }
    }

    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    private(set) var hand: [CGRect] = []
    private(set) var played: [Played] = []
    /// Etiqueta com nome e fala de cada lugar, menos o do jogador.
    private(set) var badges: [Int: CGRect] = [:]
    private(set) var mySpeech = CGRect.zero
    private(set) var center = CGRect.zero
    private(set) var vira = CGRect.zero
    private(set) var controls = CGRect.zero
    private(set) var status = CGRect.zero
    private(set) var tableZone = CGRect.zero

    private static let controlsHeight: CGFloat = 34
    private static let statusHeight: CGFloat = 20
    private static let badgeHeight: CGFloat = 34
    private static let gap: CGFloat = 8

    init(state: TrucoRules.State, size: CGSize) {
        let isDuel = state.options.table == .duel
        // Quatro alturas de carta e o que há entre elas; nas duplas, a largura também aperta.
        let fixed = Self.controlsHeight + Self.statusHeight + Self.badgeHeight + 5 * Self.gap + 8
        let byHeight = (size.height - fixed) / 4 / 1.4
        let inRow = min(byHeight, isDuel ? size.width / 6 : (size.width - 190) / 8)
        // Numa janela estreita, quem está dos lados joga embaixo da própria mão, e não ao lado: as cartas de todos crescem.
        let inColumn = min((size.height - 150) / 4 / 1.4, (size.width / 2 - 72) / 3)
        let isStacked = !isDuel && inColumn > inRow * 1.15
        metrics = CardMetrics(width: max(34, min(110, isStacked ? inColumn : inRow)))
        let (width, height) = (metrics.width, metrics.height)
        // O bastante para ver o número e o naipe de cada carta coberta em parte.
        let step = metrics.width * 0.5
        let handWidth = width + 2 * step

        // Em cima, quem está na frente: a mão e, ao lado, o que jogou.
        let top = isDuel ? 1 : 2
        let topX = (size.width - 2 * handWidth - 16) / 2
        badges[top] = CGRect(x: 0, y: 0, width: size.width, height: Self.badgeHeight)
        let topY = Self.badgeHeight
        addHand(top, state: state, x: topX, y: topY, step: step)
        addPlayed(top, state: state, x: topX + handWidth + 16, y: topY, step: step)

        // Embaixo, o jogador.
        let handY = size.height - height
        controls = CGRect(x: 0, y: handY - Self.gap - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 2, width: size.width, height: Self.statusHeight)
        let playedY = status.minY - 4 - height
        addPlayed(0, state: state, x: (size.width - handWidth) / 2, y: playedY, step: step)
        mySpeech = CGRect(x: (size.width + handWidth) / 2 + 10, y: playedY, width: 120, height: height)

        // No meio, os lados e o valor da mão.
        let middleTop = topY + height + Self.gap
        // Com os lados em duas fileiras, o painel desce para não ficar na linha das falas.
        let middleY = isStacked ? playedY - height - 6 : middleTop + max(0, playedY - middleTop - height) / 2
        if !isDuel {
            let sideY = isStacked ? middleTop + Self.badgeHeight : middleY + 6
            for (seat, isLeft) in [(3, true), (1, false)] {
                let handX = isLeft ? 0 : size.width - handWidth * 0.7
                let beside = isStacked ? 0 : handWidth * 0.7 + 10
                let playedX = isLeft ? beside : size.width - beside - handWidth
                addHand(seat, state: state, x: handX, y: sideY, step: step * 0.3)
                addPlayed(seat, state: state, x: playedX, y: isStacked ? sideY + height + Self.gap : sideY, step: step)
                badges[seat] = CGRect(x: isLeft ? 0 : size.width - 170, y: sideY - Self.badgeHeight - 2,
                                      width: 170, height: Self.badgeHeight)
            }
        }
        let sides = isDuel ? 0 : isStacked ? handWidth + 10 : handWidth * 1.7 + 20
        center = CGRect(x: sides, y: middleY, width: size.width - 2 * sides, height: height)
        if let card = state.vira {
            // A vira fica à esquerda do painel do meio.
            let origin = CGPoint(x: size.width / 2 - 62 - width, y: middleY)
            vira = CGRect(origin: origin, size: metrics.size)
            placements.append(CardPlacement(card, at: origin))
            center = CGRect(x: size.width / 2 - 54, y: middleY, width: size.width - sides - size.width / 2 + 54, height: height)
        }

        // Numa carta estreita, o apelido da manilha é mais largo que ela: o passo dá lugar a ele.
        let handStep = min(max(width + 10, 66), size.width / 3.2)
        let left = (size.width - width - handStep * CGFloat(max(0, state.hands[0].count - 1))) / 2
        for (index, card) in state.hands[0].enumerated() {
            let origin = CGPoint(x: left + CGFloat(index) * handStep, y: handY)
            placements.append(CardPlacement(card, at: origin, isFaceUp: !state.isPlayedBlind))
            hand.append(CGRect(origin: origin, size: metrics.size))
        }
        // Ao lado das cartas jogadas não há lugar para a fala; ao lado da mão, há.
        if isStacked { mySpeech = CGRect(x: size.width / 2 + handStep + width / 2 + 10, y: handY, width: 120, height: height) }
        tableZone = CGRect(x: 0, y: topY, width: size.width, height: status.minY - topY)
    }

    private mutating func addHand(_ seat: Int, state: TrucoRules.State, x: CGFloat, y: CGFloat, step: CGFloat) {
        for (index, card) in state.hands[seat].enumerated() {
            // Na mão de dez o parceiro mostra as cartas; ninguém mais mostra.
            let isFaceUp = seat == 2 && state.seesPartner(0)
            placements.append(CardPlacement(card, at: CGPoint(x: x + CGFloat(index) * step, y: y), isFaceUp: isFaceUp))
        }
    }

    private mutating func addPlayed(_ seat: Int, state: TrucoRules.State, x: CGFloat, y: CGFloat, step: CGFloat) {
        // Entre uma vaza e outra, a que acabou de terminar ainda é a que se olha.
        let shown = state.tricks.last!.plays.isEmpty && state.tricks.count > 1 ? state.tricks.count - 2 : state.tricks.count - 1
        for (index, trick) in state.tricks.enumerated() {
            guard let play = trick.plays.first(where: { $0.seat == seat }) else { continue }
            let origin = CGPoint(x: x + CGFloat(index) * step, y: y)
            placements.append(CardPlacement(play.card, at: origin, isFaceUp: !play.isCovered))
            played.append(Played(
                card: play.card, frame: CGRect(origin: origin, size: metrics.size), isCovered: play.isCovered,
                isCurrent: index == shown, isWinning: state.result(of: trick).best.contains(seat),
                visibleWidth: state.tricks.dropFirst(index + 1).contains { $0.plays.contains { $0.seat == seat } } ? step : metrics.width))
        }
    }
}
