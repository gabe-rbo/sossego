import Foundation
import HexRules
import SuiteCore
import SuiteTestSupport
import Testing

/// Aplica jogadas em notação de Hex, com "x" para a troca.
func played(_ moves: String, side: Int = 5, allowsSwap: Bool = true) throws -> HexState {
    var state = try HexRules.newGame(options: .init(side: side, allowsSwap: allowsSwap, opponent: .person), seed: 1)
    for text in moves.split(separator: " ") {
        let move: HexMove = text == "x" ? .swap : .place(point(String(text)))
        state = try #require(HexRules.applying(move, to: state), "\(text) é ilegal")
    }
    return state
}

func point(_ name: String) -> GridPoint {
    GridPoint(Int(name.dropFirst())! - 1, Int(name.unicodeScalars.first!.value) - 97)
}

@Suite struct RulesTests {
    @Test(arguments: HexRules.sides, [false, true])
    func followsTheContract(_ side: Int, _ allowsSwap: Bool) throws {
        for seed in 0..<25 as Range<UInt64> {
            let options = HexRules.Options(side: side, allowsSwap: allowsSwap, starter: .random)
            try checkRules(HexRules.self, options: options, seed: seed, choose: { state, random in
                state.canSwap && random.chance(1, in: 2) ? .swap : random.element(of: state.legalMoves)
            }, invariant: { state in
                let reds = state.board.size.points.count { state.board[$0] == .red }
                let blues = state.board.size.points.count { state.board[$0] == .blue }
                let swapped = state.hasSwapped ? 1 : 0
                #expect(reds == (state.moveCount + 1) / 2 - swapped)
                #expect(blues == state.moveCount / 2)
                #expect(state.lastStone.map { state.board[$0] == state.colorToMove.opposite } ?? (state.moveCount == 0))
                // A posição inteira também vai e volta pelo arquivo.
                let copy = try JSONDecoder().decode(HexState.self, from: JSONEncoder().encode(state))
                #expect(copy == state)
            })
        }
    }

    /// Num tabuleiro cheio exatamente uma cor liga as suas bordas.
    @Test func fullBoardsHaveOneWinner() {
        var random = SeededGenerator(seed: 3)
        for _ in 0..<2_000 {
            let side = 2 + random.int(below: 8)
            let board = randomFullBoard(side: side, random: &random)
            #expect((board.connection(of: .red) == nil) != (board.connection(of: .blue) == nil), "\(board)")
        }
    }

    @Test func eachColorHasItsOwnEdges() throws {
        #expect(try #require(HexBoard("..R\n..R\n..R")).connection(of: .red)?.count == 3)
        #expect(try #require(HexBoard("...\nBBB\n...")).connection(of: .blue)?.count == 3)
        #expect(try #require(HexBoard("RRR\n...\n...")).connection(of: .red) == nil)
        #expect(try #require(HexBoard("B..\nB..\nB..")).connection(of: .blue) == nil)
        // A diagonal curta encosta; a comprida não.
        #expect(try #require(HexBoard("..R\n.R.\nR..")).connection(of: .red) != nil)
        #expect(try #require(HexBoard("R..\n.R.\n..R")).connection(of: .red) == nil)
    }

    @Test func connectionIsAPathOfTouchingStones() {
        var random = SeededGenerator(seed: 4)
        for _ in 0..<500 {
            let board = randomFullBoard(side: 7, random: &random)
            for color in HexColor.allCases {
                guard let path = board.connection(of: color) else { continue }
                #expect(path.allSatisfy { board[$0] == color })
                #expect(zip(path, path.dropFirst()).allSatisfy { board.neighbors(of: $0).contains($1) })
                #expect(color == .red ? path.first?.row == 0 && path.last?.row == 6
                                      : path.first?.column == 0 && path.last?.column == 6)
            }
        }
    }

    @Test func swapMirrorsTheStoneAndPassesTheTurn() throws {
        let before = try played("b4")
        #expect(before.canSwap)
        let after = try #require(HexRules.applying(.swap, to: before))
        #expect(after.board.stoneCount == 1)
        #expect(after.board[point("d2")] == .blue)
        #expect(after.lastStone == point("d2"))
        #expect(after.colorToMove == .red)
        #expect(after.hasSwapped)
        // Uma pedra na diagonal troca só de cor.
        #expect(try played("c3 x").board[point("c3")] == .blue)
    }

    @Test func swapIsOnlyTheSecondMove() throws {
        #expect(HexRules.applying(.swap, to: try played("")) == nil)
        #expect(HexRules.applying(.swap, to: try played("a1 b2")) == nil)
        // Com uma pedra só no tabuleiro, mas depois da troca.
        #expect(HexRules.applying(.swap, to: try played("a1 x")) == nil)
        #expect(HexRules.applying(.swap, to: try played("a1", allowsSwap: false)) == nil)
    }

    @Test func rejectsIllegalPlacements() throws {
        let state = try played("c3")
        #expect(HexRules.applying(.place(point("c3")), to: state) == nil)
        #expect(HexRules.applying(.place(GridPoint(-1, 0)), to: state) == nil)
        #expect(HexRules.applying(.place(GridPoint(0, 5)), to: state) == nil)
    }

    @Test func theGameEndsWithTheConnection() throws {
        let state = try played("a1 b1 a2 b2 a3 b3 a4 b4 a5", allowsSwap: false)
        #expect(state.winner == .red)
        #expect(HexRules.status(of: state) == .finished(.won(by: [Seat(0)])))
        #expect(HexRules.seatToMove(in: state) == nil)
        #expect(HexRules.applying(.place(point("e5")), to: state) == nil)
    }

    @Test func startersAndSizes() throws {
        #expect(throws: HexRules.InvalidOptions.self) { try HexRules.newGame(options: .init(side: 4), seed: 1) }
        #expect(try HexRules.newGame(options: .init(starter: .human), seed: 1).computerSeat == Seat(1))
        #expect(try HexRules.newGame(options: .init(starter: .computer), seed: 1).computerSeat == Seat(0))
        #expect(try HexRules.newGame(options: .init(opponent: .person, starter: .computer), seed: 1).computerSeat == nil)
        let seats = try (0..<50 as Range<UInt64>).map {
            try HexRules.newGame(options: .init(starter: .random), seed: $0).computerSeat
        }
        #expect(Set(seats).count == 2)
    }

    private func randomFullBoard(side: Int, random: inout SeededGenerator) -> HexBoard {
        let stones = random.shuffled((0..<side * side).map { $0 % 2 == 0 ? "R" : "B" })
        let rows = (0..<side).map { stones[($0 * side)..<(($0 + 1) * side)].joined() }
        return HexBoard(rows.joined(separator: "\n"))!
    }
}

