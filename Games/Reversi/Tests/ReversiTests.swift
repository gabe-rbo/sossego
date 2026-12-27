@testable import ReversiRules
import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing

/// As peças que viram, seguindo cada linha casa por casa em vez de usar mapas de bits.
private func naiveFlips(_ position: ReversiPosition, _ point: GridPoint, _ color: ReversiColor) -> Set<GridPoint> {
    guard position.color(at: point) == nil else { return [] }
    var result: Set<GridPoint> = []
    for (dr, dc) in [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)] {
        var line: [GridPoint] = []
        var next = GridPoint(point.row + dr, point.column + dc)
        while position.color(at: next) == color.opposite {
            line.append(next)
            next = GridPoint(next.row + dr, next.column + dc)
        }
        if position.color(at: next) == color { result.formUnion(line) }
    }
    return result
}

private func board(_ text: String, _ color: ReversiColor, fewestWins: Bool = false) throws -> ReversiPosition {
    try #require(ReversiPosition(text, colorToMove: color, fewestWins: fewestWins))
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<40 as Range<UInt64> {
            let options = ReversiRules.Options(
                side: seed % 2 == 0 ? 8 : 6, freeStart: seed % 3 == 0, fewestWins: seed % 5 == 0, opponent: .person)
            var last = 0
            try checkRules(
                ReversiRules.self, options: options, seed: seed,
                choose: { state, random in random.element(of: state.position.legalPoints) },
                invariant: { state in
                    let discs = state.position.count(of: .black) + state.position.count(of: .white)
                    #expect(discs == last + 1 || last == 0, "cada jogada põe uma peça só")
                    last = discs
                    #expect(state.position.isOver || !state.position.legalPoints.isEmpty)
                })
        }
    }

    /// Contagens publicadas por Aart Bik; na nona jogada começam a aparecer passagens de vez.
    @Test func perft() {
        func count(_ position: ReversiPosition, _ depth: Int) -> Int {
            var moves: [UInt64] = []
            position.generateMoves(into: &moves, noisyOnly: false)
            if moves.isEmpty { return 1 }
            return depth == 1 ? moves.count : moves.reduce(0) { $0 + count(position.applying($1), depth - 1) }
        }
        for (index, expected) in [4, 12, 56, 244, 1396, 8200, 55092, 390_216, 3_005_288].enumerated() {
            #expect(count(ReversiPosition(), index + 1) == expected)
        }
    }

    @Test func agreesWithTheNaiveRules() {
        var random = SeededGenerator(seed: 2)
        var passes = 0, unfilled = 0
        for game in 0..<300 {
            var state = ReversiState(position: ReversiPosition(side: game % 2 == 0 ? 8 : 6))
            while !state.position.isOver {
                let position = state.position, color = position.colorToMove
                let expected = position.size.points.filter { !naiveFlips(position, $0, color).isEmpty }
                #expect(position.legalPoints == expected)
                guard let move = random.element(of: expected), let next = ReversiRules.applying(move, to: state)
                else { break }
                #expect(Set(next.lastFlips) == naiveFlips(position, move, color))
                if next.passed != nil { passes += 1 }
                state = next
            }
            let position = state.position
            for color in ReversiColor.allCases {
                #expect(position.size.points.allSatisfy { naiveFlips(position, $0, color).isEmpty })
            }
            if position.empty != 0 { unfilled += 1 }
        }
        // As partidas passaram pelos casos raros.
        #expect(passes > 20 && unfilled > 5)
    }

    @Test func passesOnlyWhenStuck() throws {
        // Depois de as pretas jogarem em a1, as brancas não têm onde jogar e as pretas continuam.
        let start = try board("""
            .OX...
            ......
            ......
            ......
            XO....
            ......
            """, .black)
        let next = try #require(ReversiRules.applying(GridPoint(0, 0), to: ReversiState(position: start)))
        #expect(next.passed == .white)
        #expect(next.position.colorToMove == .black)
        #expect(ReversiRules.seatToMove(in: next) == Seat(0))
    }

    @Test func mostOrFewestWins() throws {
        let text = """
            XXXXXX
            XXXXXX
            XXXXXX
            XXXXXX
            OOOOOO
            OOOOOO
            """
        #expect(ReversiRules.status(of: ReversiState(position: try board(text, .black))) == .finished(.won(by: [Seat(0)])))
        let inverted = try board(text, .black, fewestWins: true)
        #expect(ReversiRules.status(of: ReversiState(position: inverted)) == .finished(.won(by: [Seat(1)])))
        let tied = try board(text.replacing("XXXXXX\nOOOOOO", with: "OOOOOO\nOOOOOO"), .black)
        #expect(ReversiRules.status(of: ReversiState(position: tied)) == .finished(.draw))
    }

    @Test func freeStartFillsTheCenterFirst() throws {
        var state = try ReversiRules.newGame(options: .init(freeStart: true, opponent: .person), seed: 1)
        #expect(state.position.legalPoints == [GridPoint(3, 3), GridPoint(3, 4), GridPoint(4, 3), GridPoint(4, 4)])
        #expect(ReversiRules.applying(GridPoint(2, 3), to: state) == nil)
        for point in [GridPoint(3, 3), GridPoint(4, 4), GridPoint(3, 4), GridPoint(4, 3)] {
            state = try #require(ReversiRules.applying(point, to: state))
            #expect(state.lastFlips.isEmpty)
        }
        // Peças paralelas: possível só neste começo.
        #expect(state.position.color(at: GridPoint(3, 3)) == .black && state.position.color(at: GridPoint(3, 4)) == .black)
        #expect(state.position.legalPoints.allSatisfy { $0.row == 5 })
    }

    @Test func rejectsIllegalMoves() throws {
        let state = try ReversiRules.newGame(options: .init(), seed: 1)
        for point in [GridPoint(0, 0), GridPoint(3, 3), GridPoint(-1, 2), GridPoint(8, 8)] {
            #expect(ReversiRules.applying(point, to: state) == nil)
        }
        #expect(throws: ReversiRules.InvalidOptions.self) { try ReversiRules.newGame(options: .init(side: 7), seed: 1) }
    }
}

@Suite struct ComputerTests {
    /// Com poucas casas vazias, a jogada do computador é a que uma busca completa e simples escolheria.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre], [false, true])
    func playsTheEndPerfectly(_ level: ComputerLevel, _ fewestWins: Bool) throws {
        func value(_ position: ReversiPosition) -> Int {
            var moves: [UInt64] = []
            position.generateMoves(into: &moves, noisyOnly: false)
            guard !moves.isEmpty else {
                return (position.own.nonzeroBitCount - position.enemy.nonzeroBitCount) * (fewestWins ? -1 : 1)
            }
            return moves.map { -value(position.applying($0)) }.max()!
        }
        var random = SeededGenerator(seed: 8)
        for _ in 0..<12 {
            var state = ReversiState(position: ReversiPosition(fewestWins: fewestWins))
            while state.position.empty.nonzeroBitCount > 7, !state.position.isOver {
                guard let move = random.element(of: state.position.legalPoints), let next = state.applying(move)
                else { break }
                state = next
            }
            let position = state.position
            guard let seat = ReversiRules.seatToMove(in: state) else { continue }
            let choice = try ReversiComputer(level: level, timeLimit: nil)
                .chooseMove(from: position, seat: seat, random: &random)
            #expect(-value(position.placing(ReversiPosition.bit(choice.row, choice.column))) == value(position))
        }
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 8 : 16
        func player(_ level: ComputerLevel) -> ReversiComputer {
            var computer = ReversiComputer(level: level, timeLimit: nil)
            // Forte e Mestre jogam com uma fração do esforço de verdade, na mesma proporção.
            if stronger == .mestre {
                computer.skill.nodes /= 20
                computer.skill.endgame -= 4
            }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var start = try ReversiRules.newGame(options: .init(opponent: .person), seed: 1)
            for _ in 0..<5 {
                guard let move = random.element(of: start.position.legalPoints), let next = start.applying(move)
                else { break }
                start = next
            }
            for strongSeat in 0..<2 {
                var state = start
                while let seat = ReversiRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: ReversiRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(ReversiRules.applying(move, to: state))
                }
                points += state.position.winner.map { $0.seat.index == strongSeat ? 2 : 0 } ?? 1
            }
        }
        print("torneio: \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
