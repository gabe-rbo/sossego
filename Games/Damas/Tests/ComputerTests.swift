@testable import DamasRules
import SearchKit
import SuiteCore
import Testing

private func choose(_ text: String, _ level: ComputerLevel, rules: DamasRuleSet = .brazilian, seed: UInt64 = 1) throws -> DamasMove {
    let state = DamasState(position: try position(text, rules))
    var random = SeededGenerator(seed: seed)
    let seat = try #require(DamasRules.seatToMove(in: state))
    return try DamasComputer(level: level, timeLimit: nil)
        .chooseMove(from: DamasRules.observation(of: state, for: seat), seat: seat, random: &random)
}

@Suite struct ComputerTests {
    /// Entregar uma pedra para levar três.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre])
    func findsAShot(_ level: ComputerLevel) throws {
        let start = try position("W:W22,27,31,32:B9,10,12,18")
        let state = DamasState(position: start)
        // A resposta certa sai de uma busca independente: a melhor jogada pelo saldo de peças quatro lances depois.
        func balance(_ p: DamasPosition, _ depth: Int) -> Int {
            let moves = p.legalMoves
            if moves.isEmpty { return -100 }
            if depth <= 0, !moves[0].isCapture {
                return p.count(of: p.sideToMove) - p.count(of: p.sideToMove.opposite)
            }
            return moves.map { -balance(p.applying($0), depth - 1) }.max()!
        }
        let scores = state.legalMoves.map { ($0, -balance(start.applying($0), 4)) }
        let best = scores.map(\.1).max()!
        let good = scores.filter { $0.1 == best }.map(\.0)
        let choice = try choose("W:W22,27,31,32:B9,10,12,18", level)
        #expect(good.contains(choice), "\(choice.notation)")
    }

    @Test(arguments: ComputerLevel.allCases)
    func takesAWinInOne(_ level: ComputerLevel) throws {
        for seed in 0..<5 as Range<UInt64> {
            let move = try choose("W:W14,27,28:B9", level, seed: seed)
            #expect(move.isCapture)
        }
    }

    /// O nível fraco varia; o mesmo sorteio dá sempre a mesma jogada.
    @Test func isReproducible() throws {
        let start = DamasPosition(rules: .brazilian).notation
        for level in ComputerLevel.allCases where level < .mestre {
            #expect(try choose(start, level, seed: 4) == choose(start, level, seed: 4))
        }
        let openings = Set(try (0..<30 as Range<UInt64>).map { try choose(start, .iniciante, seed: $0) })
        #expect(openings.count >= 3)
    }

    /// No perde-ganha, entregar a última pedra ganha na hora.
    @Test(arguments: ComputerLevel.allCases)
    func givesAwayTheLastPiece(_ level: ComputerLevel) throws {
        for seed in 0..<5 as Range<UInt64> {
            let move = try choose("W:W22:B15,2", level, rules: .giveaway, seed: seed)
            #expect(move.notation == "22-18", "\(move.notation)")
        }
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados. Empate vale
    /// meio ponto.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        try compare(stronger, weaker, rules: .brazilian)
    }

    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePreviousAtTheGiveaway(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        try compare(stronger, weaker, rules: .giveaway)
    }

    private func compare(_ stronger: ComputerLevel, _ weaker: ComputerLevel, rules: DamasRuleSet) throws {
        let pairs = stronger == .mestre ? 8 : 20
        func player(_ level: ComputerLevel) -> DamasComputer {
            var computer = DamasComputer(level: level, timeLimit: nil)
            // Forte e Mestre jogam com uma fração do esforço de verdade, na mesma proporção.
            if stronger == .mestre { computer.skill.nodes /= 20 }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var start = DamasState(position: DamasPosition(rules: rules))
            for _ in 0..<4 {
                guard let move = random.element(of: start.legalMoves), let next = DamasRules.applying(move, to: start)
                else { break }
                start = next
            }
            for strongSeat in 0..<2 {
                var state = start
                while let seat = DamasRules.seatToMove(in: state) {
                    let player = players[seat.index == strongSeat ? 0 : 1]
                    let move = try player.chooseMove(
                        from: DamasRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(DamasRules.applying(move, to: state))
                }
                points += state.ending?.winner.map { $0.seat.index == strongSeat ? 2 : 0 } ?? 1
            }
        }
        print("torneio\(rules.fewestWins ? " perde-ganha" : ""): \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
