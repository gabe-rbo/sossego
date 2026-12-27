import SuiteCore
import SuiteUI
import SwiftUI
import TrilhaRules

/// A jogada que a pessoa está montando: a peça escolhida e, se ela fechou trilha, as peças a tirar.
@MainActor @Observable final class TrilhaChoice {
    struct Closing: Equatable {
        let from: TrilhaPoint?
        let to: TrilhaPoint
        var taken: Set<TrilhaPoint> = []
    }

    var selected: TrilhaPoint?
    /// A peça já está no lugar, mas a jogada só vale depois de tirar o que ela tem direito.
    var closing: Closing?

    func clear() {
        selected = nil
        closing = nil
    }

    /// O que ainda pode ser tirado para completar a jogada.
    func removable(in state: TrilhaState) -> Set<TrilhaPoint> {
        guard let closing else { return [] }
        return state.legalMoves
            .filter { $0.from == closing.from && $0.to == closing.to && $0.captures.isSuperset(of: closing.taken) }
            .reduce(into: []) { $0.formUnion($1.captures.subtracting(closing.taken)) }
    }

    /// Quantas peças a jogada tira ao todo.
    func takes(in state: TrilhaState) -> Int {
        guard let closing else { return 0 }
        return state.legalMoves.first { $0.from == closing.from && $0.to == closing.to }?.captures.count ?? 0
    }

    /// Um clique em `point`. Devolve a jogada quando ela fica completa.
    func tap(_ point: TrilhaPoint, in state: TrilhaState) -> TrilhaMove? {
        if var current = closing {
            if point == current.to || point == current.from {
                clear()
            } else if removable(in: state).contains(point) {
                current.taken.insert(point)
                if current.taken.count == takes(in: state) {
                    clear()
                    return TrilhaMove(from: current.from, to: current.to, taking: current.taken)
                }
                closing = current
            }
            return nil
        }
        let position = state.position
        if position.color(at: point) == position.colorToMove, !position.isPlacing {
            selected = state.legalMoves.contains { $0.from == point } ? point : nil
            return nil
        }
        let options = state.legalMoves.filter { $0.from == selected && $0.to == point }
        guard let first = options.first else { return nil }
        if first.captures.isEmpty {
            clear()
            return first
        }
        closing = Closing(from: selected, to: point)
        selected = nil
        return nil
    }
}

/// Uma peça com um número próprio, para ela deslizar em vez de sumir e reaparecer.
struct TrilhaStone: Identifiable {
    let id: Int
    let color: TrilhaColor
    var point: TrilhaPoint
}

/// Refaz a partida pelas regras para saber qual peça é qual, com a jogada em andamento por cima.
func trilhaStones(_ match: Match<TrilhaRules>?, closing: TrilhaChoice.Closing?) -> [TrilhaStone] {
    guard let match else { return [] }
    let start = match.initialState.position
    var stones = TrilhaPoint.all.compactMap { point in
        start.color(at: point).map { TrilhaStone(id: -1 - point.index, color: $0, point: point) }
    }
    var color = start.colorToMove
    func place(_ id: Int, _ from: TrilhaPoint?, _ to: TrilhaPoint) {
        if let from, let index = stones.firstIndex(where: { $0.point == from }) {
            stones[index].point = to
        } else {
            stones.append(TrilhaStone(id: id, color: color, point: to))
        }
    }
    for (index, entry) in match.entries.prefix(match.cursor).enumerated() {
        place(index, entry.move.from, entry.move.to)
        let captures = entry.move.captures
        if !captures.isEmpty { stones.removeAll { captures.contains($0.point) } }
        color = color.opposite
    }
    if let closing { place(match.cursor, closing.from, closing.to) }
    return stones
}
