@testable import DamasRules
import SuiteCore
import Testing

private func perft(_ position: DamasPosition, _ depth: Int) -> Int {
    let moves = position.legalMoves
    return depth == 1 ? moves.count : moves.reduce(0) { $0 + perft(position.applying($1), depth - 1) }
}

func position(_ text: String, _ rules: DamasRuleSet = .brazilian) throws -> DamasPosition {
    try #require(DamasPosition(text, rules: rules), "posição inválida: \(text)")
}

/// Um valor de cada regra sorteado.
func randomRules(_ random: inout SeededGenerator) -> DamasRuleSet {
    let isMandatory = random.chance(3, in: 4)
    return DamasRuleSet(
        side: random.chance(1, in: 3) ? 10 : 8, darkStarts: random.chance(1, in: 2),
        mandatoryCapture: isMandatory, majorityCapture: random.chance(1, in: 2),
        menCaptureBackward: random.chance(1, in: 2), flyingKings: random.chance(1, in: 2),
        crownsMidCapture: random.chance(1, in: 2), kingMoveLimit: 15,
        fewestWins: isMandatory && random.chance(1, in: 3))
}

@Suite struct MoveTests {
    /// Contagens publicadas por outros programas: World Draughts Forum (10 por 10) e Aart Bik (americanas).
    @Test(arguments: [
        (DamasRuleSet.international, [9, 81, 658, 4265, 27117, 167140, 1_049_442]),
        (.american, [7, 49, 302, 1469, 7361, 36768, 179_740, 845_931]),
    ])
    func perftFromTheStart(_ rules: DamasRuleSet, _ expected: [Int]) {
        for (index, count) in expected.enumerated() {
            #expect(perft(DamasPosition(rules: rules), index + 1) == count)
        }
    }

    @Test func perftWithKingsAndCrowdedBoards() throws {
        let kings = try position("B:W6,9,10,11,20,21,22,23,30,K31,33,37,41,42,43,44,46:BK17,K24", .international)
        for (index, count) in [14, 55, 1168, 5432, 87195].enumerated() { #expect(perft(kings, index + 1) == count) }
        let crowded = try position("W:W25,27,28,30,32,33,34,35,37,38:B12,13,14,16,18,19,21,23,24,26", .international)
        for (index, count) in [6, 12, 30, 73, 215, 590, 1944, 6269, 22369].enumerated() {
            #expect(perft(crowded, index + 1) == count)
        }
    }

    /// Posições de partidas ao acaso e posições soltas cheias de damas, com regras sorteadas.
    @Test func agreesWithTheNaiveGenerator() {
        var random = SeededGenerator(seed: 11)
        var checked = 0, longest = 0
        func check(_ position: DamasPosition) {
            let moves = position.legalMoves
            let geometry = position.geometry
            let found = moves.map { move in
                NaiveBoard.Outcome(
                    from: geometry.point(of: move.from), to: geometry.point(of: move.to),
                    taken: Set((0..<geometry.count).filter { move.captured >> UInt64($0) & 1 != 0 }.map(geometry.point)),
                    endsAsKing: position.applying(move).piece(at: move.to)!.isKing)
            }
            #expect(Set(found) == NaiveBoard(position).outcomes(), "\(position.notation) \(position.rules)")
            #expect(Set(found).count == found.count, "lance repetido em \(position.notation)")
            for move in moves { #expect(!position.routes(of: move).isEmpty) }
            longest = max(longest, moves.map(\.captureCount).max() ?? 0)
            checked += 1
        }
        for _ in 0..<150 {
            var current = DamasPosition(rules: randomRules(&random))
            for _ in 0..<80 {
                check(current)
                guard let move = random.element(of: current.legalMoves) else { break }
                current = current.applying(move)
            }
        }
        while checked < 12_000 {
            let rules = randomRules(&random)
            let geometry = DamasGeometry.of(side: rules.side)
            var (white, black, kings) = (UInt64(0), UInt64(0), UInt64(0))
            for square in 0..<geometry.count {
                switch random.int(below: 6) {
                case 0: white |= 1 << UInt64(square)
                case 1: black |= 1 << UInt64(square)
                default: continue
                }
                if random.chance(1, in: 3) { kings |= 1 << UInt64(square) }
            }
            if let loose = DamasPosition(
                rules: rules, white: white, black: black, kings: kings,
                sideToMove: random.chance(1, in: 2) ? .white : .black) { check(loose) }
        }
        #expect(longest >= 5)
    }

    @Test func notationRoundTrips() throws {
        let text = "B:W21,K30:B5,K7"
        #expect(try position(text).notation == text)
        #expect(DamasPosition("W:W21:B21", rules: .brazilian) == nil)
        #expect(DamasPosition("W:W2:B21", rules: .brazilian) == nil, "pedra branca na fileira de coroação")
        #expect(DamasPosition("W:W40:B21", rules: .brazilian) == nil, "casa fora do tabuleiro")
    }
}
