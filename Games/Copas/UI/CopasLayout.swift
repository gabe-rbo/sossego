import CardCore
import CardUI
import CopasRules
import SwiftUI

/// Geometria da mesa. O jogador fica embaixo e a mesa gira no sentido do relógio: o lugar 1 está à esquerda,
/// o 2 em frente e o 3 à direita.
struct CopasLayout {
    enum Zone: Hashable { case table }

    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    private(set) var hand: [CGRect] = []
    /// A vaza que se olha: a que está em andamento ou, antes de alguém abrir a próxima, a que acabou.
    private(set) var trick: [(play: CopasRules.Play, frame: CGRect)] = []
    private(set) var trickWinner: Int?
    /// Nome e pontos de cada lugar.
    private(set) var badges: [CGRect] = []
    /// Onde vai o placar: no meio durante a troca e no lugar da mão quando a rodada acaba.
    private(set) var scoreSheet = CGRect.zero
    private(set) var status = CGRect.zero
    private(set) var controls = CGRect.zero
    private(set) var tableZone = CGRect.zero
    /// Quanto aparece de cada carta da mão.
    private(set) var handStep: CGFloat = 0

    static let badgeSize = CGSize(width: 128, height: 40)
    private static let statusHeight: CGFloat = 20
    private static let controlsHeight: CGFloat = 32

    init(state: CopasRules.State, size: CGSize) {
        let fixed = Self.badgeSize.height + Self.statusHeight + Self.controlsHeight + 34
        // A mão, a vaza (1,6 altura) e meia altura da mão da frente.
        let byHeight = (size.height - fixed) / (3.15 * 1.4)
        let byWidth = min(size.width / 7.4, (size.width - 2 * Self.badgeSize.width) / 4.4)
        metrics = CardMetrics(width: max(40, min(200, byHeight, byWidth)))
        let (width, height) = (metrics.width, metrics.height)

        // Embaixo: a mão, os botões e a frase.
        let handY = size.height - height
        controls = CGRect(x: 0, y: handY - height * 0.08 - 4 - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 2, width: size.width, height: Self.statusHeight)

        // Em cima: a mão da frente, com a etiqueta ao lado.
        let closed = metrics.closedStep
        let topCount = CGFloat(max(0, state.hands[2].count - 1))
        addClosed(state.hands[2], from: CGPoint(x: (size.width - width - topCount * closed) / 2, y: -height * 0.45),
                  dx: closed, dy: 0)
        let topHandBottom = height * 0.55

        let tableTop = topHandBottom + Self.badgeSize.height + 6
        let tableBottom = status.minY - 4
        let middle = CGPoint(x: size.width / 2, y: (tableTop + tableBottom) / 2)
        let cross = min(height * 1.6, tableBottom - tableTop)
        scoreSheet = state.phase == .over
            ? CGRect(x: 0, y: controls.maxY, width: size.width, height: size.height - controls.maxY)
            : CGRect(x: 0, y: middle.y - cross / 2, width: size.width, height: cross)

        // Dos lados: as mãos em coluna, com a etiqueta em cima.
        let sideStep = min(closed * 0.7, max(2, (tableBottom - tableTop - height - Self.badgeSize.height) / 12))
        let sideHeight = height + sideStep * 12
        let sideY = max(tableTop - 10 + Self.badgeSize.height, middle.y - sideHeight / 2 + Self.badgeSize.height / 2)
        addClosed(state.hands[1], from: CGPoint(x: -width * 0.35, y: sideY), dx: 0, dy: sideStep)
        addClosed(state.hands[3], from: CGPoint(x: size.width - width * 0.65, y: sideY), dx: 0, dy: sideStep)

        let badge = Self.badgeSize
        badges = [
            CGRect(x: 0, y: controls.midY - badge.height / 2, width: badge.width, height: badge.height),
            CGRect(x: 0, y: sideY - badge.height - 6, width: badge.width, height: badge.height),
            CGRect(x: (size.width - badge.width) / 2, y: topHandBottom + 4, width: badge.width, height: badge.height),
            CGRect(x: size.width - badge.width, y: sideY - badge.height - 6, width: badge.width, height: badge.height),
        ]

        addTrick(state, middle: middle, cross: cross)

        let count = CGFloat(state.hands[0].count)
        handStep = min(width * 0.78, (size.width - width) / 12)
        let left = (size.width - width - handStep * max(0, count - 1)) / 2
        for (index, card) in state.hands[0].enumerated() {
            let origin = CGPoint(x: left + CGFloat(index) * handStep, y: handY)
            placements.append(CardPlacement(card, at: origin))
            hand.append(CGRect(origin: origin, size: metrics.size))
        }
        tableZone = CGRect(x: 0, y: 0, width: size.width, height: status.minY)
    }

    private mutating func addClosed(_ cards: [Card], from origin: CGPoint, dx: CGFloat, dy: CGFloat) {
        for (index, card) in cards.enumerated() {
            let position = CGPoint(x: origin.x + CGFloat(index) * dx, y: origin.y + CGFloat(index) * dy)
            placements.append(CardPlacement(card, at: position, isFaceUp: false))
        }
    }

    private mutating func addTrick(_ state: CopasRules.State, middle: CGPoint, cross: CGFloat) {
        guard state.phase != .pass, var shown = state.tricks.last else { return }
        if shown.plays.isEmpty, state.tricks.count > 1 { shown = state.tricks[state.tricks.count - 2] }
        trickWinner = shown.winner
        let (width, height) = (metrics.width, metrics.height)
        let reach = (cross - height) / 2
        // Quatro colunas, cada carta mais perto de quem a jogou: nenhuma cobre outra.
        let shift = width * 1.08
        for play in shown.plays {
            let offset = [CGPoint(x: shift * 0.5, y: reach), CGPoint(x: -shift * 1.5, y: 0),
                          CGPoint(x: -shift * 0.5, y: -reach), CGPoint(x: shift * 1.5, y: 0)][play.seat]
            let origin = CGPoint(x: middle.x - width / 2 + offset.x, y: middle.y - height / 2 + offset.y)
            placements.append(CardPlacement(play.card, at: origin))
            trick.append((play, CGRect(origin: origin, size: metrics.size)))
        }
    }
}
