import Darwin
import Dispatch
import SuiteCore

/// Adversário do Canteiro. Tudo está à vista, então ele joga com o mesmo jardim que a pessoa vê.
public struct CanteiroComputer: ComputerPlayer {
    public typealias Rules = CanteiroRules

    enum Skill {
        /// Qualquer lugar permitido, com uma das maiores peças que sorteou.
        case careless
        /// Escolhe pelo gosto, com variação: quanto maior o número, mais solto.
        case taste(looseness: Float)
        /// Simula partidas antes de escolher, em árvores paralelas que votam.
        case search(playouts: Int, trees: Int)

        static func of(_ level: ComputerLevel) -> Skill {
            switch level {
            case .iniciante: .careless
            case .casual: .taste(looseness: 2.2)
            case .intermediario: .taste(looseness: 0.5)
            case .forte: .search(playouts: 120, trees: 1)
            case .mestre: .search(playouts: 900, trees: 4)
            }
        }
    }

    public let level: ComputerLevel
    var skill: Skill
    let taste: CanteiroTaste

    public init(level: ComputerLevel) { self.init(level: level, taste: CanteiroTaste(weights: CanteiroWeights.values)) }

    init(level: ComputerLevel, taste: CanteiroTaste) {
        self.level = level
        self.taste = taste
        skill = .of(level)
    }

    public func chooseMove(from state: CanteiroState, seat: Seat, random: inout SeededGenerator) throws -> CanteiroRules.Move {
        try Task.checkCancellation()
        let garden = state.garden, color = state.turn
        switch skill {
        case .careless:
            var spots: [CanteiroGarden.Spot] = []
            garden.forEachSpot(color) {
                spots.append($0)
                return true
            }
            let tries = (0..<2).map { _ in CanteiroRules.Move(random.element(of: spots)!) }
            return tries.max { $0.piece.size < $1.piece.size }!
        case let .taste(looseness):
            // Sorteio pela chance, mais espalhado quanto maior a folga.
            let list = taste.candidates(garden, color)
            let powers = list.map { pow($0.chance, 1 / looseness) }
            var pick = Float(random.int(below: 1 << 24)) / Float(1 << 24) * powers.reduce(0, +)
            for (index, power) in powers.enumerated() {
                pick -= power
                if pick <= 0 { return .init(list[index].spot) }
            }
            return .init(list.last!.spot)
        case let .search(playouts, count):
            let trees = (0..<count).map { _ in
                CanteiroSearch(root: garden, turn: color, options: state.options, settings: .init(playouts: playouts),
                               taste: taste, seed: random.next())
            }
            withUnsafeCurrentTask { task in
                nonisolated(unsafe) let (task, trees) = (task, trees)
                DispatchQueue.concurrentPerform(iterations: count) { index in
                    trees[index].run { task?.isCancelled ?? false }
                }
            }
            try Task.checkCancellation()
            var votes: [CanteiroGarden.Spot: Float] = [:]
            for tree in trees { for result in tree.results { votes[result.spot, default: 0] += result.visits } }
            // Empates se decidem pela ordem das jogadas, para a mesma semente dar a mesma partida.
            let order = trees[0].results.map(\.spot)
            return .init(order.max { votes[$0]! < votes[$1]! }!)
        }
    }
}
