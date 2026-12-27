import CardCore
import PortUI
import SuiteUI
import SwiftCrossUI

/// Onde cada carta aparece agora, a caminho de onde o jogo a pôs.
@MainActor final class CardStage: SwiftCrossUI.ObservableObject {
    struct Drag {
        var start: CGPoint
        var hit: Card?
        var cards: [Card]
        var translation = CGSize.zero
        var isMoving = false
    }

    /// Fora das salas cada carta física tem identidade própria.
    private enum ID: Hashable {
        case card(Card)
        case number(Int)
    }

    private struct Sprite {
        var card: Card
        var visibleHeight: CGFloat?
        var from: CGPoint
        var to: CGPoint
        /// 0 aberta, 1 fechada.
        var fromTurn: Double
        var toTurn: Double
        var start: ContinuousClock.Instant
        var isFlying = false

        func state(at now: ContinuousClock.Instant) -> (place: CGPoint, turn: Double, isDone: Bool) {
            let time = min(1, max(0, (now - start) / CardStage.duration))
            // Sai depressa e pousa devagar.
            let eased = 1 - pow(1 - time, 3)
            return (
                CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased),
                fromTurn + (toTurn - fromTurn) * eased, time >= 1)
        }
    }

    private nonisolated static let duration = Duration.milliseconds(260)

    let link = CanvasLink()
    var drag: Drag?
    private var sprites: [ID: Sprite] = [:]
    private var order: [ID] = []
    private var selection: Set<Card> = []
    private var metrics = CardMetrics(width: 20)
    private var identities = CardIdentities()

    // MARK: Mudanças

    func show(_ placements: [CardPlacement], selection: Set<Card>, metrics: CardMetrics, isAnimated: Bool) {
        let now = ContinuousClock.now
        // Ao mudar o tamanho da janela, tudo já nasce no lugar novo.
        let moves = isAnimated && self.metrics == metrics
        let ids = RoomCenter.shared.isActive ? identities.ids(for: placements).map(ID.number) : placements.map { .card($0.card) }
        var next: [ID: Sprite] = [:]
        next.reserveCapacity(ids.count)
        for (index, (id, placement)) in zip(ids, placements).enumerated() {
            let rise = selection.contains(placement.card) ? metrics.height * 0.08 : 0
            let place = CGPoint(x: placement.origin.x, y: placement.origin.y - rise)
            let turn = placement.isFaceUp ? 0.0 : 1
            var sprite = Sprite(card: placement.card, from: place, to: place, fromTurn: turn, toTurn: turn, start: now)
            if moves, let old = sprites[id] {
                if old.to == place, old.toTurn == turn {
                    sprite = old
                    sprite.card = placement.card
                } else {
                    (sprite.from, sprite.fromTurn, _) = old.state(at: now)
                    sprite.isFlying = old.to != place
                }
            }
            sprite.visibleHeight = placements.visibleHeight(at: index)
            next[id] = sprite
        }
        (sprites, order, self.selection, self.metrics) = (next, ids, selection, metrics)
        link.isAnimating = sprites.values.contains { !$0.state(at: now).isDone && ($0.from != $0.to || $0.fromTurn != $0.toTurn) }
    }

    func moveDrag(to point: CGPoint) {
        guard var current = drag else { return }
        current.translation = CGSize(width: point.x - current.start.x, height: point.y - current.start.y)
        if hypot(current.translation.width, current.translation.height) > 4, !current.cards.isEmpty { current.isMoving = true }
        drag = current
        if current.isMoving { link.redraw() }
    }

    /// Solta as cartas: daqui elas voltam, ou seguem para onde o jogo as puser.
    func endDrag() -> Drag? {
        guard let finished = drag else { return nil }
        drag = nil
        guard finished.isMoving else { return finished }
        for (id, sprite) in sprites where finished.cards.contains(sprite.card) {
            var released = sprite
            released.from = CGPoint(x: sprite.to.x + finished.translation.width, y: sprite.to.y + finished.translation.height)
            released.start = .now
            released.isFlying = true
            sprites[id] = released
        }
        link.isAnimating = true
        return finished
    }

    // MARK: Desenho

    func draw(_ context: inout GraphicsContext) {
        let now = ContinuousClock.now
        var resting: [(Sprite, CGPoint, Double)] = [], flying = resting, held = resting
        var isMoving = false
        for sprite in order.compactMap({ sprites[$0] }) {
            let state = sprite.state(at: now)
            if let drag, drag.isMoving, drag.cards.contains(sprite.card) {
                held.append((sprite, CGPoint(x: sprite.to.x + drag.translation.width, y: sprite.to.y + drag.translation.height), state.turn))
                continue
            }
            if !state.isDone { isMoving = true }
            // Quem voa passa por cima das outras até pousar.
            if sprite.isFlying, !state.isDone { flying.append((sprite, state.place, state.turn)) }
            else { resting.append((sprite, state.place, state.turn)) }
        }
        // Em um monte, só a carta de cima aparece.
        var covered: Set<Int> = [], seen: Set<[Int]> = []
        for index in resting.indices.reversed() {
            let (_, place, turn) = resting[index]
            guard turn == 0 || turn == 1 else { continue }
            if !seen.insert([Int(place.x.rounded()), Int(place.y.rounded())]).inserted { covered.insert(index) }
        }
        for (index, item) in resting.enumerated() where !covered.contains(index) { paint(item, context) }
        for item in flying { paint(item, context) }
        for item in held {
            drawShadow(at: item.1, context)
            paint(item, context)
        }
        if link.isAnimating != isMoving { link.isAnimating = isMoving }
    }

    /// Contornos cada vez maiores e fracos somados parecem uma sombra macia.
    private func drawShadow(at place: CGPoint, _ context: GraphicsContext) {
        let card = CGRect(origin: CGPoint(x: place.x, y: place.y + 5), size: metrics.size)
        for spread in stride(from: CGFloat(-2), through: 8, by: 2) {
            let path = Path(roundedRect: card.insetBy(dx: -spread, dy: -spread), cornerRadius: metrics.cornerRadius + max(0, spread))
            context.fill(path, with: .color(.black.opacity(0.05)))
        }
    }

    private func paint(_ item: (sprite: Sprite, place: CGPoint, turn: Double), _ context: GraphicsContext) {
        var context = context
        context.translateBy(x: item.place.x, y: item.place.y)
        if item.turn != 0, item.turn != 1 {
            // A carta vira em torno do próprio meio.
            context.translateBy(x: metrics.width / 2, y: 0)
            context.scaleBy(x: max(0.02, abs(cos(item.turn * .pi))), y: 1)
            context.translateBy(x: -metrics.width / 2, y: 0)
        }
        CardPainter(metrics: metrics).draw(
            item.sprite.card, isFaceUp: item.turn < 0.5, visibleHeight: item.sprite.visibleHeight, in: &context)
        if selection.contains(item.sprite.card) {
            let frame = CGRect(origin: .zero, size: metrics.size).insetBy(dx: 1.5, dy: 1.5)
            context.stroke(Path(roundedRect: frame, cornerRadius: metrics.cornerRadius), with: .color(Theme.selection), lineWidth: 3)
        }
    }
}
