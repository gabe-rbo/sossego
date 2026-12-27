import Darwin
import PlayoutKit
import SuiteCore

/// Quanto cada coisa pesa quando o computador avalia uma jogada ou uma colcha, em pontos.
struct FuxicoTaste: Sendable {
    /// Parte dos pontos de uma linha que já conta quando ela fica só em parte cheia.
    var partial: Float = 0.45
    /// Quanto vale avançar em uma fileira, coluna ou cor quase completa.
    var row: Float = 0.5
    var column: Float = 1.6
    var color: Float = 2.2
    /// Custo de cada lugar que falta para encher a linha.
    var missing: Float = 0.6
    /// Abrir a próxima rodada.
    var first: Float = 1.4
    /// Pegar mais de uma vez, para as linhas maiores.
    var each: Float = 0.25
}

/// O Fuxico visto pela busca. Os sorteios das próximas rodadas são imaginados a partir do que falta sair do saco.
struct FuxicoPosition: PlayoutGame {
    typealias Move = FuxicoRules.Move

    var table: FuxicoTable
    let taste: FuxicoTaste
    /// Rodadas inteiras simuladas depois desta antes de avaliar.
    let roundsAhead: Int

    var mover: Int? { table.isOver ? nil : table.turn }

    func imagine(_ dice: inout PlayoutDice) {}

    func forEachMove(_ body: (Move, Float) -> Void) {
        forEachScored { move, score in body(move, expf(score * 0.5)) }
    }

    @inline(__always) func forEachScored(_ body: (Move, Float) -> Void) {
        let seat = table.turn
        for basket in 0...table.basketCount {
            for color in 0..<5 {
                let count = table.count(basket, color)
                guard count > 0 else { continue }
                let takesThimble = basket == table.center && table.hasThimble
                for row in 0..<5 where table.accepts(seat, color, row) {
                    body(Move(basket: basket, color: color, row: row), score(seat, color, count, row, takesThimble))
                }
                body(Move(basket: basket, color: color, row: Move.floor), score(seat, color, count, Move.floor, takesThimble))
            }
        }
    }

    /// Ganho estimado em pontos.
    private func score(_ seat: Int, _ color: Int, _ count: Int, _ row: Int, _ takesThimble: Bool) -> Float {
        var score: Float = takesThimble ? taste.first : 0
        var dropped = takesThimble ? 1 : 0
        if row < 5 {
            let had = table.lineCount(seat, row), now = min(row + 1, had + count)
            dropped += had + count - now
            let place = promise(seat, row, color)
            let missing = row + 1 - now
            score += Float(now - had) * taste.each
            score += missing == 0 ? place : place * taste.partial * Float(now) / Float(row + 1) - Float(missing) * taste.missing
        } else {
            dropped += count
        }
        var slot = table.floorCount(seat)
        while dropped > 0, slot < 7 {
            score -= Float(FuxicoTable.floorCosts[slot])
            slot += 1
            dropped -= 1
        }
        return score
    }

    /// Pontos de costurar esta cor nesta fileira, contando o que ela aproxima.
    private func promise(_ seat: Int, _ row: Int, _ color: Int) -> Float {
        let column = FuxicoTable.column(color, row: row)
        var inRow = 0, inColumn = 0, inColor = 0
        for index in 0..<5 {
            if table.isSewn(seat, row, index) { inRow += 1 }
            if table.isSewn(seat, index, column) { inColumn += 1 }
            if table.isSewn(seat, index, FuxicoTable.column(color, row: index)) { inColor += 1 }
        }
        func pull(_ count: Int, _ weight: Float) -> Float { weight * Float(count * count) / 8 }
        return Float(table.worth(seat, row, column)) + pull(inRow, taste.row) + pull(inColumn, taste.column) + pull(inColor, taste.color)
    }

    mutating func play(_ move: Move, _ dice: inout PlayoutDice) {
        table.take(move.basket, move.color, to: move.row)
        if table.isRoundOver {
            table.sew()
            if !table.isOver { table.deal { dice.int(below: $0) } }
        }
    }

    /// A melhor jogada pela estimativa, com um pouco de acaso.
    func quickMove(_ dice: inout PlayoutDice, noise: Float) -> Move? {
        var best: Move?, bestScore = -Float.infinity
        forEachScored { move, score in
            let score = score + dice.unit() * noise
            if score > bestScore { (best, bestScore) = (move, score) }
        }
        return best
    }

    mutating func finish(_ dice: inout PlayoutDice) -> Values {
        let last = table.round + roundsAhead
        while !table.isOver, table.round <= last, let move = quickMove(&dice, noise: 1.5) { play(move, &dice) }
        var totals = Values(repeating: 0)
        for seat in 0..<table.players { totals[seat] = Float(table.score(seat)) + (table.isOver ? 0 : potential(seat)) }
        var values = Values(repeating: 0)
        for seat in 0..<table.players {
            var rival = -Float.infinity
            for other in 0..<table.players where other != seat { rival = max(rival, totals[other]) }
            let lead = totals[seat] - rival
            values[seat] = table.isOver ? 0.85 * (lead > 0 ? 1 : lead == 0 ? 0.5 : 0) + 0.15 / (1 + expf(-lead / 12))
                : 1 / (1 + expf(-lead / 12))
        }
        return values
    }

    /// O que a colcha e as linhas ainda prometem.
    private func potential(_ seat: Int) -> Float {
        var total: Float = seat == table.turn ? taste.first : 0
        for index in 0..<5 {
            var row = 0, column = 0, color = 0
            for other in 0..<5 {
                if table.isSewn(seat, index, other) { row += 1 }
                if table.isSewn(seat, other, index) { column += 1 }
                if table.isSewn(seat, other, FuxicoTable.column(index, row: other)) { color += 1 }
            }
            total += Float(row * row) * 3 / 25 * 0.6 + Float(column * column) * 6 / 25 * 0.6 + Float(color * color) * 9 / 25 * 0.6
            if let waiting = table.lineColor(seat, index) {
                total += promise(seat, index, waiting) * taste.partial * Float(table.lineCount(seat, index)) / Float(index + 1)
            }
        }
        return total
    }
}

/// Adversário do Fuxico. Só vê a mesa: o que vai sair do saco ele imagina.
public struct FuxicoComputer: ComputerPlayer {
    public typealias Rules = FuxicoRules

    enum Skill {
        /// Escolhe pela estimativa, somando a cada jogada um acaso de até tantos pontos.
        case glance(noise: Float)
        case search(playouts: Int, trees: Int, roundsAhead: Int)

        static func of(_ level: ComputerLevel) -> Skill {
            switch level {
            case .iniciante: .glance(noise: 9)
            case .casual: .glance(noise: 1.5)
            case .intermediario: .search(playouts: 8, trees: 1, roundsAhead: 0)
            case .forte: .search(playouts: 120, trees: 1, roundsAhead: 0)
            case .mestre: .search(playouts: 2500, trees: 4, roundsAhead: 1)
            }
        }
    }

    public let level: ComputerLevel
    var skill: Skill
    var taste = FuxicoTaste()

    public init(level: ComputerLevel) {
        self.level = level
        skill = .of(level)
    }

    public func chooseMove(from table: FuxicoTable, seat: Seat, random: inout SeededGenerator) throws -> FuxicoRules.Move {
        try Task.checkCancellation()
        switch skill {
        case .glance(let noise):
            var dice = PlayoutDice(seed: random.next())
            return FuxicoPosition(table: table, taste: taste, roundsAhead: 0).quickMove(&dice, noise: noise)!
        case let .search(playouts, trees, roundsAhead):
            let root = FuxicoPosition(table: table, taste: taste, roundsAhead: roundsAhead)
            let results = try PlayoutSearch.vote(
                root: root, settings: .init(playouts: playouts), trees: trees, limit: .seconds(3), random: &random
            ) { ($0.basket, $0.color, $0.row) < ($1.basket, $1.color, $1.row) }
            return results[0].move
        }
    }
}
