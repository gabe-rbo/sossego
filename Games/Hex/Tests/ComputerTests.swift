@testable import HexRules
import SuiteCore
import Testing

private func choose(_ state: HexState, _ computer: HexComputer, seed: UInt64 = 1) throws -> HexMove {
    var random = SeededGenerator(seed: seed)
    let seat = state.colorToMove.seat
    return try computer.chooseMove(from: HexRules.observation(of: state, for: seat), seat: seat, random: &random)
}

/// Sem limite de tempo, para o resultado não depender da máquina.
private func steady(_ level: ComputerLevel) -> HexComputer { HexComputer(level: level, timeLimit: nil) }

private func observe(_ board: HexBoard, _ color: HexColor) -> HexObservation { HexObservation(board: board, color: color) }

/// Resolve tabuleiros de até 4 por 4 por força bruta. Tem a sua própria geometria em bits, separada da do jogo.
private struct Solver {
    private var known: [UInt32: Bool] = [:]

    /// Se `color`, que joga agora, ganha com jogo perfeito.
    mutating func wins(_ board: HexBoard, _ color: HexColor) -> Bool {
        var stones: [HexColor: UInt32] = [.red: 0, .blue: 0]
        for point in board.size.points {
            // O tabuleiro do Azul entra espelhado: assim as duas cores ligam de cima a baixo.
            if let stone = board[point] { stones[stone]! |= Self.bit(point, stone, board.side) }
        }
        return wins(stones[color]!, stones[color.opposite]!, board.side)
    }

    private static func bit(_ point: GridPoint, _ color: HexColor, _ side: Int) -> UInt32 {
        color == .red ? 1 << UInt32(point.row * side + point.column) : 1 << UInt32(point.column * side + point.row)
    }

    private mutating func wins(_ mine: UInt32, _ theirs: UInt32, _ side: Int) -> Bool {
        if Self.isConnected(theirs, side) { return false }
        // Pela simetria, quem joga agora é sempre tratado como a mesma cor.
        let key = mine | theirs << 16
        if let answer = known[key] { return answer }
        var answer = false
        for row in 0..<side {
            for column in 0..<side where !answer {
                let here: UInt32 = 1 << UInt32(row * side + column)
                let there: UInt32 = 1 << UInt32(column * side + row)
                guard mine & here == 0, theirs & there == 0 else { continue }
                answer = !wins(theirs, mine | here, side)
            }
        }
        known[key] = answer
        return answer
    }

    private static func isConnected(_ stones: UInt32, _ side: Int) -> Bool {
        let row: UInt32 = (1 << UInt32(side)) - 1
        let firstColumn = (0..<side).reduce(UInt32(0)) { $0 | 1 << UInt32($1 * side) }
        let lastColumn = firstColumn << UInt32(side - 1)
        let n = UInt32(side)
        var reached = stones & row
        while true {
            let (notFirst, notLast) = (reached & ~firstColumn, reached & ~lastColumn)
            let next = (reached | notFirst >> 1 | notLast << 1 | reached << n | reached >> n
                | notFirst << (n - 1) | notLast >> (n - 1)) & stones
            if next == reached { return reached >> (n * (n - 1)) != 0 }
            reached = next
        }
    }
}

extension HexBoard {
    fileprivate func placing(_ point: GridPoint, _ color: HexColor) -> HexBoard {
        var next = self
        next[point] = color
        return next
    }
}

private func randomBoard(side: Int, stones: Int, random: inout SeededGenerator) -> HexBoard {
    var board = HexBoard(side: side)
    for (index, point) in random.shuffled(board.size.points).prefix(stones).enumerated() {
        board[point] = index % 2 == 0 ? .red : .blue
    }
    return board
}

@Suite struct ComputerTests {
    // MARK: Peças da busca contra a força bruta

    /// Uma ligação "garantida" tem de ganhar mesmo com o adversário jogando agora.
    @Test func guaranteedConnectionsReallyWin() {
        var random = SeededGenerator(seed: 11)
        var solver = Solver()
        var found = 0
        for _ in 0..<3_000 {
            let stones = 4 + 2 * random.int(below: 4)
            let board = randomBoard(side: 4, stones: stones, random: &random)
            // Com número par de pedras quem joga é o Vermelho, e a garantia testada é a do Azul.
            guard HexConnection.isGuaranteed(HexGrid(board), HexGrid.blue) else { continue }
            found += 1
            #expect(HexDistance(HexGrid(board), HexGrid.blue).missing != nil)
            let redWins = solver.wins(board, .red)
            #expect(!redWins, "\(board)")
        }
        #expect(found > 100)
    }

    /// Casa morta: trocar a cor dela nunca muda quem ganha, seja qual for o resto.
    @Test func deadCellsNeverMatter() {
        var random = SeededGenerator(seed: 12)
        var found = 0
        for _ in 0..<400 {
            let board = randomBoard(side: 5, stones: 12, random: &random)
            let grid = HexGrid(board)
            for point in board.emptyPoints {
                let cell = grid.index(point)
                let code = (0..<6).reduce(0) { $0 | Int(grid.cells[cell + grid.ring[$1]]) << (2 * $1) }
                guard HexDeadCells.table[code] else { continue }
                found += 1
                for _ in 0..<20 {
                    var full = board
                    for other in board.emptyPoints { full[other] = random.chance(1, in: 2) ? .red : .blue }
                    let asRed = full.placing(point, .red).connection(of: .red) != nil
                    let asBlue = full.placing(point, .blue).connection(of: .red) != nil
                    #expect(asRed == asBlue, "\(board) \(point.hexName)")
                }
            }
        }
        #expect(found > 100)
    }

    @Test func distanceFindsEveryWinInOne() {
        var random = SeededGenerator(seed: 13)
        for _ in 0..<1_500 {
            let board = randomBoard(side: 5, stones: 8 + random.int(below: 10), random: &random)
            for color in HexColor.allCases where HexColor.allCases.allSatisfy({ board.connection(of: $0) == nil }) {
                let expected = Set(board.emptyPoints.filter { board.placing($0, color).connection(of: color) != nil })
                let grid = HexGrid(board)
                #expect(Set(HexDistance(grid, color.rawValue).winningCells.map(grid.point)) == expected, "\(board)")
            }
        }
    }

    // MARK: Jogadas

    /// Em tabuleiros pequenos os níveis altos nunca deixam escapar uma vitória.
    @Test(arguments: [ComputerLevel.forte, .mestre]) func playsSmallBoardsPerfectly(_ level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 14)
        var solver = Solver()
        var decided = 0
        for seed in 0..<250 as Range<UInt64> {
            let board = randomBoard(side: 4, stones: 4 + 2 * random.int(below: 3), random: &random)
            guard board.connection(of: .red) == nil, solver.wins(board, .red) else { continue }
            decided += 1
            let move = try steady(level).chooseMove(from: observe(board, .red), seat: Seat(0), random: &random)
            guard case .place(let point) = move else { Issue.record("troca ilegal"); continue }
            let blueWins = solver.wins(board.placing(point, .red), .blue)
            #expect(!blueWins, "\(seed)\n\(board)\n\(point.hexName)")
        }
        #expect(decided > 80)
    }

    /// Troca exatamente quando a primeira pedra ganha com jogo perfeito.
    @Test func swapsExactlyTheWinningOpenings() throws {
        var solver = Solver()
        for point in HexBoard(side: 4).size.points {
            let board = HexBoard(side: 4).placing(point, .red)
            var random = SeededGenerator(seed: 1)
            let move = try steady(.mestre).chooseMove(
                from: HexObservation(board: board, color: .blue, canSwap: true), seat: Seat(1), random: &random)
            let blueWins = solver.wins(board, .blue)
            #expect((move == .swap) == !blueWins, "\(point.hexName)")
        }
    }

    @Test(arguments: ComputerLevel.allCases, [7, 9, 11, 13])
    func swapsTheCenterAndKeepsAwayFromTheCorner(_ level: ComputerLevel, _ side: Int) throws {
        guard level >= .intermediario else { return }
        #expect(try choose(played(GridPoint(side / 2, side / 2).hexName, side: side), steady(level)) == .swap)
        #expect(try choose(played("a1", side: side), steady(level)) != .swap)
    }

    /// Quando o adversário pode trocar, não oferece o centro; sem a troca, começa nele.
    @Test(arguments: ComputerLevel.allCases, HexRules.sides)
    func opensSensibly(_ level: ComputerLevel, _ side: Int) throws {
        let center = HexMove.place(GridPoint(side / 2, side / 2))
        for seed in 0..<20 as Range<UInt64> {
            #expect(try choose(played("", side: side), steady(level), seed: seed) != center)
            #expect(try choose(played("", side: side, allowsSwap: false), steady(level), seed: seed) == center)
        }
    }

    @Test(arguments: ComputerLevel.allCases) func winsAndBlocksInOne(_ level: ComputerLevel) throws {
        for seed in 0..<10 as Range<UInt64> {
            // O Vermelho fecha a coluna; o Azul é obrigado a impedir.
            let winning = try played("c1 a1 c2 a2 c3 a3 c4 a4", allowsSwap: false)
            let winner = try HexRules.applying(choose(winning, steady(level), seed: seed), to: winning)?.winner
            #expect(winner == .red)
            let blocked = try choose(played("c1 b5 c2 a2 c3 a3 c4", allowsSwap: false), steady(level), seed: seed)
            #expect(blocked == .place(point("c5")))
        }
    }

    /// Com a vitória garantida, o computador termina sem enrolar, mesmo contra um adversário que só atrapalha.
    @Test(arguments: [ComputerLevel.intermediario, .mestre]) func finishesWonGames(_ level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 5)
        // Pontes do topo à base num tabuleiro de 9: faltam no máximo cinco pedras.
        var state = try played("e2 a1 d4 a2 c6 a3 b8 a4", side: 9, allowsSwap: false)
        for _ in 0..<5 where state.winner == nil {
            let move = try choose(state, steady(level), seed: random.next())
            state = try #require(HexRules.applying(move, to: state))
            if state.winner == nil {
                let reply = random.element(of: state.legalMoves)!
                state = try #require(HexRules.applying(reply, to: state))
            }
        }
        #expect(state.winner == .red)
    }

    @Test(arguments: ComputerLevel.allCases) func selfPlayIsLegalAndRepeatable(_ level: ComputerLevel) throws {
        for side in [5, 7] {
            func game() throws -> [HexMove] {
                var state = try played("", side: side)
                var moves: [HexMove] = []
                var seed: UInt64 = 0
                while state.winner == nil {
                    seed += 1
                    moves.append(try choose(state, steady(level), seed: seed))
                    state = try #require(HexRules.applying(moves.last!, to: state))
                }
                return moves
            }
            #expect(try game() == game())
        }
    }

    @Test func searchStaysWithinItsMemory() throws {
        var random = SeededGenerator(seed: 1)
        let search = HexSearch(HexBoard(side: 13), color: .red, settings: .init(playouts: 300_000), random: &random)
        _ = try search.run(deadline: nil)
        #expect(search.memoryUsed < 16 << 20)
    }
}

/// Medidas de relógio, uma de cada vez e com folga para uma máquina ocupada.
@Suite(.serialized) struct ComputerClockTests {
    private func search(_ limit: Duration) throws -> HexMove {
        var computer = HexComputer(level: .mestre, timeLimit: limit)
        computer.skill.playouts = 100_000_000
        return try choose(played("d5 g7", side: 13), computer)
    }

    @Test func respectsTheTimeLimit() throws {
        let start = ContinuousClock.now
        _ = try search(.milliseconds(200))
        #expect(ContinuousClock.now - start < .milliseconds(700))
    }

    @Test func cancelsQuickly() async throws {
        // A hora é vista dentro da busca: com a máquina cheia, este teste pode esperar segundos pela vez de continuar.
        let task = Task.detached {
            #expect(throws: CancellationError.self) { try search(.seconds(30)) }
            return ContinuousClock.now
        }
        try await Task.sleep(for: .milliseconds(150))
        let start = ContinuousClock.now
        task.cancel()
        #expect(await task.value - start < .milliseconds(500))
    }
}
