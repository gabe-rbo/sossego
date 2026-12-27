import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import GomokuRules

private let points = Array(GomokuBoard.size.points)

/// O tabuleiro com as fileiras dadas a partir da linha `row`, e o resto vazio.
private func board(_ rows: [String], from row: Int = 4) -> GomokuBoard {
    let empty = String(repeating: ".", count: 15)
    let lines = (0..<15).map { index in
        rows.indices.contains(index - row) ? rows[index - row] + empty.dropFirst(rows[index - row].count) : Substring(empty)
    }
    return GomokuBoard(lines.joined(separator: "\n"))!
}

/// Todas as linhas de cinco casas, contadas sem usar nada das regras.
private let windows: [[GridPoint]] = points.flatMap { point in
    [(0, 1), (1, 0), (1, 1), (1, -1)].compactMap { down, right in
        let line = (0..<5).map { GridPoint(point.row + $0 * down, point.column + $0 * right) }
        return line.allSatisfy(GomokuBoard.size.contains) ? line : nil
    }
}

private func hasFive(_ board: GomokuBoard, _ color: GomokuColor, exactly: Bool) -> Bool {
    windows.contains { line in
        guard line.allSatisfy({ board.color(at: $0) == color }) else { return false }
        let down = line[1].row - line[0].row, right = line[1].column - line[0].column
        return !exactly || board.color(at: GridPoint(line[0].row - down, line[0].column - right)) != color
            && board.color(at: GridPoint(line[4].row + down, line[4].column + right)) != color
    }
}

@Suite struct RulesTests {
    private func randomMove(_ state: GomokuState, _ random: inout SeededGenerator) -> GomokuMove? {
        if case .choosing(let canExtend) = state.phase {
            return random.element(of: canExtend ? [.take(.black), .take(.white), .extend] : [.take(.black), .take(.white)])
        }
        return random.element(of: points.filter(state.canPlace)).map { .place($0) }
    }

    @Test(arguments: GomokuRules.Opening.allCases)
    func followsTheContract(_ opening: GomokuRules.Opening) throws {
        for seed in 0..<12 as Range<UInt64> {
            try checkRules(
                GomokuRules.self, options: .init(opening: opening, exactlyFive: seed % 2 == 0, opponent: .person), seed: seed,
                choose: { state, random in self.randomMove(state, &random) },
                invariant: { state in
                    let black = points.count { state.board.color(at: $0) == .black }
                    let white = points.count { state.board.color(at: $0) == .white }
                    #expect(black - white == state.board.count % 2 && black + white == state.board.count)
                })
        }
    }

    /// Joga em uma área pequena, onde linhas de todo tamanho aparecem, e compara com a contagem simples.
    @Test func agreesWithTheNaiveRules() throws {
        var lines = 0, longer = 0
        for seed in 0..<240 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            let exactly = seed % 2 == 0
            var state = try GomokuRules.newGame(options: .init(exactlyFive: exactly, opponent: .person), seed: seed)
            let row = random.int(below: 8), column = random.int(below: 8)
            while state.ending == nil {
                // Em algumas partidas ninguém fecha cinco exatas, para sobrarem linhas de seis.
                let avoids = seed % 4 == 0
                let free = points.filter {
                    state.canPlace(at: $0) && !(avoids && state.applying(.place($0))?.ending != nil) && $0.row >= row && $0.row < row + 8 && $0.column >= column && $0.column < column + 8
                }
                // Põe onde a própria cor já é forte, para chegar a linhas de seis.
                guard let point = random.shuffled(free).max(by: { a, b in
                    strength(state, a) < strength(state, b)
                }) else { break }
                let color = state.colorToMove
                state = try #require(GomokuRules.applying(.place(point), to: state))
                let won = hasFive(state.board, color, exactly: exactly)
                #expect((state.ending == .line(color)) == won)
                #expect(state.winningStones.isEmpty == !won)
                if exactly, !won, hasFive(state.board, color, exactly: false) { longer += 1 }
                if won { lines += 1 }
            }
        }
        #expect(lines > 100 && longer > 5, "\(lines) \(longer)")
    }

    private func strength(_ state: GomokuState, _ point: GridPoint) -> Int {
        windows.filter { $0.contains(point) }.map { line in
            line.count { state.board.color(at: $0) == state.colorToMove }
        }.max() ?? 0
    }

    @Test func sixOnlyCountsInTheFreeRule() throws {
        let start = board(["XXX.XX", "OOO.OO"])
        for exactly in [false, true] {
            let state = GomokuState(board: start, exactlyFive: exactly)
            let next = try #require(state.applying(.place(GridPoint(4, 3))))
            #expect(next.ending == (exactly ? nil : .line(.black)))
            #expect(next.winningStones.count == (exactly ? 0 : 6))
        }
    }

    @Test func distantOpeningRestrictsBlack() throws {
        var state = try GomokuRules.newGame(options: .init(opening: .pro, opponent: .person), seed: 1)
        #expect(points.filter(state.canPlace) == [GomokuBoard.center])
        state = try #require(state.applying(.place(GomokuBoard.center)))
        #expect(points.filter(state.canPlace).count == 224)
        state = try #require(state.applying(.place(GridPoint(6, 7))))
        #expect(!state.canPlace(at: GridPoint(9, 9)) && state.canPlace(at: GridPoint(10, 7)))
        #expect(points.filter(state.canPlace).count == 200)
        state = try #require(state.applying(.place(GridPoint(10, 7))))
        #expect(state.canPlace(at: GridPoint(8, 8)))
    }

    @Test func swapOpeningAssignsColors() throws {
        func play(_ moves: [GomokuMove]) throws -> GomokuState {
            try moves.reduce(GomokuRules.newGame(options: .init(opening: .swap, opponent: .person), seed: 1)) {
                try #require(GomokuRules.applying($1, to: $0))
            }
        }
        let three = [GridPoint(7, 7), GridPoint(7, 8), GridPoint(9, 9)].map(GomokuMove.place)
        #expect(try play(Array(three.prefix(2))).seatToMove == Seat(0))
        let choice = try play(three)
        #expect(choice.seatToMove == Seat(1) && choice.phase == .choosing(canExtend: true))
        #expect(choice.applying(.place(GridPoint(1, 1))) == nil)

        // A próxima pedra é branca, então quem ficou com as brancas joga.
        #expect(try play(three + [.take(.white)]).seatToMove == Seat(1))
        #expect(try play(three + [.take(.black)]).seatToMove == Seat(0))
        #expect(try play(three + [.take(.black)]).color(of: Seat(1)) == .black)

        let five = try play(three + [.extend, .place(GridPoint(5, 5)), .place(GridPoint(5, 9))])
        #expect(five.seatToMove == Seat(0) && five.phase == .choosing(canExtend: false))
        #expect(five.applying(.extend) == nil)
        let last = try #require(five.applying(.take(.black)))
        #expect(last.seatToMove == Seat(1) && last.colorToMove == .white && last.board.count == 5)
    }
}

@Suite struct ComputerTests {
    private func random(_ seed: UInt64, stones: Int) -> GomokuBoard {
        var random = SeededGenerator(seed: seed), board = GomokuBoard()
        let row = random.int(below: 9), column = random.int(below: 9)
        let area = points.filter { $0.row >= row && $0.row < row + 7 && $0.column >= column && $0.column < column + 7 }
        for (index, point) in random.shuffled(area).prefix(stones).enumerated() {
            board.place(index % 2 == 0 ? .black : .white, at: point)
        }
        return board
    }

    /// As tabelas dizem o mesmo que pôr as pedras e procurar as linhas uma a uma.
    @Test func ranksAgreeWithTheNaiveCount() {
        var fives = 0, fours = 0
        for seed in 0..<60 as Range<UInt64> {
            let board = random(seed, stones: 12 + Int(seed % 5) * 4), exactly = seed % 2 == 0
            let color: GomokuColor = board.count % 2 == 0 ? .black : .white
            let node = GomokuNode(board: board, toMove: color, exactlyFive: exactly)
            func completes(_ board: GomokuBoard, _ point: GridPoint, _ color: GomokuColor) -> Bool {
                var next = board
                next.place(color, at: point)
                return !next.line(through: point, exactly: exactly).isEmpty
            }
            for point in points where board.color(at: point) == nil {
                for isOpponent in [false, true] {
                    let side = isOpponent ? color.opposite : color
                    let ranks = node.ranks(at: point, forOpponent: isOpponent)
                    #expect(ranks.contains(GomokuRank.five) == completes(board, point, side))
                    if ranks.contains(GomokuRank.five) { fives += 1; continue }
                    var next = board
                    next.place(side, at: point)
                    let before = Set(points.filter { board.color(at: $0) == nil && completes(board, $0, side) })
                    let after = points.filter { next.color(at: $0) == nil && !before.contains($0) && completes(next, $0, side) }
                    // Sem linhas prontas antes, as casas novas que completam cinco dizem se a pedra faz quatro.
                    if before.isEmpty {
                        #expect((ranks.max()! >= GomokuRank.four) == !after.isEmpty)
                        #expect(after.count < 2 || ranks.count { $0 >= GomokuRank.four } + (ranks.contains(GomokuRank.openFour) ? 1 : 0) >= 2)
                        fours += after.isEmpty ? 0 : 1
                    }
                }
            }
        }
        #expect(fives > 20 && fours > 200, "\(fives) \(fours)")
    }

    /// Chegar à mesma posição jogando ou montando dá o mesmo resultado, em qualquer ordem.
    @Test func searchPositionsAreConsistent() {
        for seed in 0..<80 as Range<UInt64> {
            var random = SeededGenerator(seed: seed), state = GomokuState(board: GomokuBoard(), exactlyFive: seed % 2 == 0)
            var node = GomokuNode(board: state.board, toMove: .black, exactlyFive: state.exactlyFive)
            while state.ending == nil {
                var moves: [UInt8] = [], fresh: [UInt8] = []
                node.generateMoves(into: &moves, noisyOnly: false)
                let built = GomokuNode(board: state.board, toMove: state.colorToMove, exactlyFive: state.exactlyFive)
                built.generateMoves(into: &fresh, noisyOnly: false)
                #expect(node.key == built.key && node.evaluation == built.evaluation && moves == fresh)
                #expect(Set(moves).count == moves.count)
                let move = random.element(of: moves)!, point = GridPoint(Int(move) / 15, Int(move) % 15)
                guard let next = state.applying(.place(point)) else { Issue.record("casa ocupada"); return }
                state = next
                node = node.applying(move)
                #expect(node.isLost == (state.ending != nil && state.ending != .full))
            }
        }
    }

    private func choose(_ level: ComputerLevel, _ board: GomokuBoard) throws -> GridPoint? {
        var random = SeededGenerator(seed: 1)
        let state = GomokuState(board: board)
        guard case .place(let point) = try GomokuComputer(level: level, timeLimit: nil).chooseMove(
            from: state, seat: state.seatToMove!, random: &random) else { return nil }
        return point
    }

    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre])
    func winsAndBlocks(_ level: ComputerLevel) throws {
        // Completa a própria linha antes de impedir a do outro.
        #expect(try choose(level, board(["..XXXX.", "..OOOO."])).map { [GridPoint(4, 1), GridPoint(4, 6)].contains($0) } == true)
        // Impede a quatro com uma ponta só.
        #expect(try choose(level, board([".OXXXX.", "..OO.O."])) == GridPoint(4, 6))
        // Uma três aberta vira quatro aberta.
        #expect(try choose(level, board(["...XXX...", "...OO.O.."])).map { [GridPoint(4, 2), GridPoint(4, 6)].contains($0) } == true)
    }

    /// Uma quatro que obriga a resposta e prepara a segunda: precisa ver quatro jogadas à frente.
    @Test(arguments: [ComputerLevel.forte, .mestre])
    func findsForcedWins(_ level: ComputerLevel) throws {
        var state = GomokuState(board: board([
            "...OXXX....",
            "...........",
            "......X....",
            "......X....",
            "..O...X....",
            "...O..O.O..",
        ]))
        var random = SeededGenerator(seed: 2)
        for _ in 0..<9 where state.ending == nil {
            let move = try GomokuComputer(level: .mestre == level || state.colorToMove == .white ? .mestre : level, timeLimit: nil)
                .chooseMove(from: state, seat: state.seatToMove!, random: &random)
            state = try #require(state.applying(move))
        }
        #expect(state.ending == .line(.black))
    }

    @Test(arguments: ComputerLevel.allCases)
    func playsEveryOpening(_ level: ComputerLevel) throws {
        for opening in GomokuRules.Opening.allCases {
            for seed in 0..<3 as Range<UInt64> {
                var random = SeededGenerator(seed: seed)
                var computer = GomokuComputer(level: level, timeLimit: nil)
                computer.skill.nodes = min(computer.skill.nodes, 5000)
                var state = try GomokuRules.newGame(options: .init(opening: opening, opponent: .person), seed: seed)
                for _ in 0..<12 {
                    guard let seat = state.seatToMove else { break }
                    let move = try computer.chooseMove(from: state, seat: seat, random: &random)
                    state = try #require(GomokuRules.applying(move, to: state))
                }
                #expect(state.phase == .playing)
            }
        }
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 6 : stronger == .forte ? 8 : 20
        func player(_ level: ComputerLevel) -> GomokuComputer {
            var computer = GomokuComputer(level: level, timeLimit: nil)
            // O Mestre joga com uma fração do esforço de verdade.
            if level == .mestre { computer.skill.nodes /= 8 }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var opening = GomokuBoard()
            // Só servem aberturas em que ninguém já está ganhando.
            while true {
                opening = GomokuBoard()
                while opening.count < 5 {
                    let point = GridPoint(4 + random.int(below: 7), 4 + random.int(below: 7))
                    if opening.color(at: point) == nil { opening.place(opening.count % 2 == 0 ? .black : .white, at: point) }
                }
                let node = GomokuNode(board: opening, toMove: .white, exactlyFive: false)
                let score = try AlphaBeta<GomokuNode>(limits: SearchLimits(depth: 8, nodes: stronger == .mestre ? 20_000 : 2_000))
                    .run(from: node).candidates.compactMap(\.score).max() ?? .max
                if !node.isForced, (-25...25).contains(score) { break }
            }
            for strongSeat in 0..<2 {
                var state = GomokuState(board: opening)
                while let seat = GomokuRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: GomokuRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(GomokuRules.applying(move, to: state))
                }
                if case .line(let color) = state.ending { points += state.seat(of: color).index == strongSeat ? 2 : 0 } else { points += 1 }
            }
        }
        print("torneio: \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
