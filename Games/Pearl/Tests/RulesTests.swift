import Foundation
import PearlRules
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> PearlBoard { PearlBoard(rows: rows)! }

@Suite struct PearlBoardTests {
    @Test func edgesFitTogether() {
        let board = board("..*", "o..")
        #expect(board.edgeCount == 7)
        for edge in 0..<board.edgeCount {
            let (a, b) = board.ends(of: edge)
            #expect(a < b)
            #expect(board.edge(from: a, a.row == b.row ? .right : .down) == edge)
            #expect(board.edge(from: b, a.row == b.row ? .left : .up) == edge)
        }
        #expect(board.edge(from: GridPoint(0, 0), .up) == nil)
        #expect(board.edge(from: GridPoint(1, 2), .right) == nil)
        #expect(board.pearl(at: GridPoint(0, 2)) == .black && board.pearl(at: GridPoint(1, 0)) == .white)
        #expect(PearlBoard(rows: board.rows) == board)
    }

    @Test func refusesInvalidBoards() {
        for rows in [[], [""], ["o.", "."], ["4"], ["x"], ["-"]] { #expect(PearlBoard(rows: rows) == nil, "\(rows)") }
    }
}

@Suite struct PearlStatusTests {
    /// Em tabuleiros minúsculos, confere a vitória em todos os conjuntos de linhas.
    @Test func matchesTheReferenceForEveryPosition() {
        var boards = RandomBoards(seed: 6)
        var solved = 0
        var checked = 0
        while checked < 60 {
            let (board, solutions) = boards.next()
            guard board.edgeCount <= 13 else { continue }
            checked += 1
            for mask in 0..<1 << board.edgeCount {
                let lines = Set((0..<board.edgeCount).filter { mask >> $0 & 1 == 1 })
                let isSolved = PearlRules.status(of: solvedState(board, lines)).isFinished
                #expect(isSolved == solutions.contains(lines), "\(board.rows) \(lines)")
                solved += isSolved ? 1 : 0
            }
        }
        #expect(solved > 60)
    }

    @Test func analysisDescribesTheBoard() {
        let board = board("*....", ".....", "..o..", ".....", ".....")
        func edge(_ row: Int, _ column: Int, _ direction: GridDirection) -> Int {
            board.edge(from: GridPoint(row, column), direction)!
        }
        func analysis(lines: [Int], blocked: [Int] = []) -> PearlAnalysis {
            PearlAnalysis(of: PearlState(board: board, marks: (0..<board.edgeCount).map {
                lines.contains($0) ? .line : blocked.contains($0) ? .blocked : .empty
            })!)
        }
        let (black, white) = (GridPoint(0, 0), GridPoint(2, 2))
        let blank = analysis(lines: [])
        #expect(blank.pearls == [black: .pending, white: .pending])
        #expect(!blank.isSolved && blank.closedEdges.isEmpty && blank.crowdedCells.isEmpty)

        // Falta a virada ao lado da branca.
        let straight = [edge(2, 1, .right), edge(2, 2, .right)]
        #expect(analysis(lines: straight).pearls[white] == .pending)
        #expect(analysis(lines: straight + [edge(2, 1, .up), edge(2, 3, .right)]).pearls[white] == .satisfied)
        #expect(analysis(lines: straight + [edge(2, 1, .left), edge(2, 3, .right)]).pearls[white] == .violated)
        #expect(analysis(lines: [], blocked: [edge(0, 1, .right)]).pearls[black] == .violated)

        #expect(analysis(lines: [edge(0, 0, .right), edge(0, 1, .down)]).pearls[black] == .violated, "virou cedo demais")

        // Um laço de quatro casas, com um rabicho que sai dele.
        let square = [edge(3, 3, .right), edge(3, 3, .down), edge(4, 3, .right), edge(3, 4, .down)]
        let closed = analysis(lines: square + [edge(3, 3, .left)])
        #expect(closed.closedEdges == Set(square))
        #expect(closed.crowdedCells == [GridPoint(3, 3)])
        #expect(!closed.isSolved)
    }
}

@Suite struct PearlMoveTests {
    private let start = PearlState(board: board("...", "...", "..."))

    @Test func gestureChangesSeveralEdgesAtOnce() throws {
        let both = PearlMove(changes: [.init(edge: 0, mark: .line), .init(edge: 11, mark: .blocked)])
        let state = try #require(PearlRules.applying(both, to: start))
        #expect(state.marks[0] == .line && state.marks[11] == .blocked)
        #expect(state.marks.count { $0 == .empty } == 10)
        #expect(PearlRules.applying(PearlMove(.empty, at: 0), to: state)?.marks[0] == .empty)
        #expect(PearlRules.applying(PearlMove(.blocked, at: 0), to: state)?.marks[0] == .blocked)
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            PearlMove(changes: []), PearlMove(.empty, at: 0), PearlMove(.line, at: 12), PearlMove(.line, at: -1),
            PearlMove(changes: [.init(edge: 0, mark: .line), .init(edge: 0, mark: .blocked)]),
        ]
        for move in illegal { #expect(PearlRules.applying(move, to: start) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in PearlSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = PearlOptions(size: size, difficulty: .easy)
                let blank = try PearlRules.newGame(options: options, seed: seed)
                try checkRules(PearlRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let edges = random.shuffled(state.marks.indices).prefix(1 + random.int(below: 3))
                        let move = PearlMove(changes: edges.map { .init(edge: $0, mark: random.element(of: PearlMark.allCases)!) })
                        if PearlRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in #expect(state.board == blank.board) })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> PearlState { try JSONDecoder().decode(PearlState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"board":["o.",".*"],"marks":"-x.."}"#).marks == [.line, .blocked, .empty, .empty])
        for json in [
            #"{"board":["o.",".*"],"marks":""}"#,
            #"{"board":["o.",".*"],"marks":"....."}"#,
            #"{"board":["o.",".*"],"marks":"-o.."}"#,
            #"{"board":["o4",".*"],"marks":"...."}"#,
            #"{"board":["o.","."],"marks":"...."}"#,
            #"{"board":[],"marks":""}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
