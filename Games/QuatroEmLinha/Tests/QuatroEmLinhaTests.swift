@testable import QuatroEmLinhaRules
import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing

/// O quadro como pilhas de peças, sem mapas de bits, para conferir as regras por outro caminho.
private struct NaiveBoard {
    let rows: Int, goal: Int
    var stacks: [[FourColor]]

    init(_ position: FourPosition) {
        (rows, goal) = (position.rows, position.goal)
        stacks = Array(repeating: [], count: position.columns)
    }

    func hasLine(_ color: FourColor) -> Bool {
        func at(_ column: Int, _ height: Int) -> FourColor? {
            stacks.indices.contains(column) && stacks[column].indices.contains(height) ? stacks[column][height] : nil
        }
        for column in stacks.indices {
            for height in 0..<rows {
                for (dc, dh) in [(1, 0), (0, 1), (1, 1), (1, -1)]
                where (0..<goal).allSatisfy({ at(column + $0 * dc, height + $0 * dh) == color }) { return true }
            }
        }
        return false
    }

    func legal(_ color: FourColor, pops: Bool) -> Set<FourMove> {
        Set(stacks.indices.filter { stacks[$0].count < rows }.map(FourMove.drop)
            + stacks.indices.filter { pops && stacks[$0].first == color }.map(FourMove.pop))
    }

    mutating func play(_ move: FourMove, _ color: FourColor) {
        switch move {
        case .drop(let column): stacks[column].append(color)
        case .pop(let column): stacks[column].removeFirst()
        }
    }
}

private func board(
    _ text: String, _ color: FourColor, goal: Int = 4, pops: Bool = false, lineLoses: Bool = false
) throws -> FourPosition {
    try #require(FourPosition(text, colorToMove: color, goal: goal, allowsPop: pops, lineLoses: lineLoses))
}

private func options(_ seed: UInt64) -> QuatroEmLinhaRules.Options {
    .init(board: FourBoardSize.allCases[Int(seed % 3)], goal: seed % 4 == 3 ? 5 : 4, allowsPop: seed % 5 < 2,
          lineLoses: seed % 7 < 2, opponent: .person)
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<60 as Range<UInt64> {
            try checkRules(
                QuatroEmLinhaRules.self, options: options(seed), seed: seed, maxMoves: 120,
                choose: { state, random in state.ending == nil ? random.element(of: state.position.legalMoves) : nil })
        }
    }

    @Test func agreesWithTheNaiveRules() throws {
        var random = SeededGenerator(seed: 4)
        var endings: [String: Int] = [:]
        for seed in 0..<800 as Range<UInt64> {
            let options = options(seed)
            var state = try QuatroEmLinhaRules.newGame(options: options, seed: seed)
            var naive = NaiveBoard(state.position)
            var seen: [String: Int] = [state.position.text + "X": 1]
            while state.ending == nil {
                let position = state.position, color = position.colorToMove
                #expect(Set(position.legalMoves) == naive.legal(color, pops: options.allowsPop))
                let move = random.element(of: position.legalMoves)!
                state = try #require(QuatroEmLinhaRules.applying(move, to: state))
                naive.play(move, color)
                let lines = [color, color.opposite].filter { naive.hasLine($0) }
                #expect(state.position.lineOwner == lines.first)
                #expect(state.position.linePoints.isEmpty == lines.isEmpty)
                let next = state.position
                seen[next.text + (next.colorToMove == .green ? "X" : "O"), default: 0] += 1
                let count = seen[next.text + (next.colorToMove == .green ? "X" : "O")]!
                switch state.ending {
                case .line(let winner):
                    #expect(lines.first == (options.lineLoses ? winner.opposite : winner))
                    endings[lines.count == 2 ? "duas" : "linha", default: 0] += 1
                case .repetition:
                    #expect(count == 3 && lines.isEmpty)
                    endings["repetição", default: 0] += 1
                case .full:
                    #expect(naive.legal(next.colorToMove, pops: options.allowsPop).isEmpty && lines.isEmpty)
                    endings["cheio", default: 0] += 1
                case nil:
                    #expect(count < 3 && lines.isEmpty)
                    #expect(!naive.legal(next.colorToMove, pops: options.allowsPop).isEmpty)
                }
            }
        }
        #expect(endings["linha", default: 0] > 400 && endings["cheio", default: 0] > 10)
        #expect(endings["duas", default: 0] > 0, "tirar uma peça às vezes forma linhas dos dois lados")
    }

    /// Posições diferentes depois de cada lance no quadro de 7 por 6 (sequência A212693 da OEIS).
    @Test func countsKnownPositions() {
        var level: Set<FourPosition> = [FourPosition()]
        for expected in [7, 49, 238, 1120, 4263, 16422, 54859] {
            level = Set(level.flatMap { position in position.legalMoves.map(position.playing) })
            #expect(level.count == expected)
        }
    }

    @Test func threeTimesTheSamePositionIsADraw() throws {
        var state = try QuatroEmLinhaRules.newGame(options: .init(allowsPop: true, opponent: .person), seed: 1)
        // As duas pessoas põem uma peça e tiram a mesma peça.
        let cycle: [FourMove] = [.drop(0), .drop(6), .pop(0), .pop(6)]
        for move in cycle + cycle {
            #expect(state.ending == nil)
            state = try #require(QuatroEmLinhaRules.applying(move, to: state))
        }
        #expect(state.ending == .repetition)
        #expect(QuatroEmLinhaRules.status(of: state) == .finished(.draw))
    }

    @Test func poppingLowersTheColumnAndOnlyTakesYourOwn() throws {
        let start = try board("""
            .......
            .......
            .......
            X......
            O......
            XO.....
            """, .green, pops: true)
        #expect(start.isLegal(.pop(0)) && !start.isLegal(.pop(1)) && !start.isLegal(.pop(2)))
        let next = start.playing(.pop(0))
        #expect(next.text == """
            .......
            .......
            .......
            .......
            X......
            OO.....
            """)
        let plain = try board(start.text, .green)
        #expect(!plain.isLegal(.pop(0)))
    }

    @Test func aLineWinsOrLoses() throws {
        let text = """
            .......
            .......
            .......
            .......
            OOO....
            XXX....
            """
        for lineLoses in [false, true] {
            let state = FourState(position: try board(text, .green, lineLoses: lineLoses))
            let next = try #require(QuatroEmLinhaRules.applying(.drop(3), to: state))
            #expect(next.ending == .line(winner: lineLoses ? .orange : .green))
            #expect(next.position.linePoints == Set((0..<4).map { GridPoint(5, $0) }))
            #expect(next.lastPoint == GridPoint(5, 3))
            #expect(QuatroEmLinhaRules.applying(.drop(5), to: next) == nil)
        }
        // Com meta cinco, quatro ainda não bastam.
        let five = FourState(position: try board(text, .green, goal: 5))
        #expect(QuatroEmLinhaRules.applying(.drop(3), to: five)?.ending == nil)
    }

    @Test func rejectsIllegalMoves() throws {
        var state = try QuatroEmLinhaRules.newGame(options: .init(opponent: .person), seed: 1)
        for move in [FourMove.drop(-1), .drop(7), .pop(0)] {
            #expect(QuatroEmLinhaRules.applying(move, to: state) == nil)
        }
        for _ in 0..<6 { state = try #require(QuatroEmLinhaRules.applying(.drop(2), to: state)) }
        #expect(QuatroEmLinhaRules.applying(.drop(2), to: state) == nil)
        #expect(FourPosition("X......\n" + Array(repeating: ".......", count: 5).joined(separator: "\n"),
                             colorToMove: .green) == nil, "peça no ar")
        #expect(throws: QuatroEmLinhaRules.InvalidOptions.self) {
            try QuatroEmLinhaRules.newGame(options: .init(goal: 3), seed: 1)
        }
    }
}

@Suite struct ComputerTests {
    /// Com poucas casas vazias, Forte e Mestre escolhem uma jogada que uma busca completa e simples aprova.
    @Test(arguments: [ComputerLevel.forte, .mestre], [false, true])
    func playsTheEndPerfectly(_ level: ComputerLevel, _ lineLoses: Bool) throws {
        func value(_ position: FourPosition) -> Int {
            if let winner = position.winner { return winner == position.colorToMove ? 1 : -1 }
            return position.legalMoves.map { -value(position.playing($0)) }.max() ?? 0
        }
        var random = SeededGenerator(seed: 8), checked = 0
        while checked < 12 {
            var state = FourState(position: FourPosition(lineLoses: lineLoses))
            while state.ending == nil, state.position.plies < 33 {
                state = state.applying(random.element(of: state.position.legalMoves)!)!
            }
            guard state.ending == nil else { continue }
            checked += 1
            let move = try QuatroEmLinhaComputer(level: level, timeLimit: nil).chooseMove(
                from: QuatroEmLinhaRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
            #expect(-value(state.position.playing(move)) == value(state.position))
        }
    }

    /// De Casual para cima, ninguém deixa passar uma vitória nem uma linha pronta do adversário.
    @Test(arguments: ComputerLevel.allCases.dropFirst())
    func winsAndBlocks(_ level: ComputerLevel) throws {
        let text = """
            .......
            .......
            .......
            X......
            XO.....
            XOO....
            """
        var random = SeededGenerator(seed: 1)
        for color in FourColor.allCases {
            let move = try QuatroEmLinhaComputer(level: level, timeLimit: nil).chooseMove(
                from: FourObservation(position: try board(text, color), previousKeys: []), seat: color.seat,
                random: &random)
            #expect(move == .drop(0))
        }
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 10 : 20
        func player(_ level: ComputerLevel) -> QuatroEmLinhaComputer {
            var computer = QuatroEmLinhaComputer(level: level, timeLimit: nil)
            // O Mestre joga com uma fração do esforço de verdade.
            if level == .mestre { computer.skill.nodes /= 10 }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var start = FourState(position: FourPosition())
            for _ in 0..<4 { start = start.applying(random.element(of: start.position.legalMoves)!)! }
            for strongSeat in 0..<2 {
                var state = start
                while let seat = QuatroEmLinhaRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: QuatroEmLinhaRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(QuatroEmLinhaRules.applying(move, to: state))
                }
                if case .line(let winner) = state.ending { points += winner.seat.index == strongSeat ? 2 : 0 } else { points += 1 }
            }
        }
        print("torneio: \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
