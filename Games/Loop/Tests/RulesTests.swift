import Foundation
import LoopRules
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> LoopBoard { LoopBoard(rows: rows)! }

@Suite struct LoopBoardTests {
    @Test func edgesFitTogether() {
        let board = board("..3", "0..")
        #expect(board.edgeCount == 17)
        for edge in 0..<board.edgeCount {
            let (a, b) = board.ends(of: edge)
            #expect(a < b && board.isHorizontal(edge) == (a.row == b.row))
            #expect(board.edge(from: a, a.row == b.row ? .right : .down) == edge)
            #expect(board.edge(from: b, a.row == b.row ? .left : .up) == edge)
            #expect(board.edges(at: a).contains(edge) && board.edges(at: b).contains(edge))
        }
        for cell in board.size.points {
            let edges = board.edges(around: cell)
            #expect(Set(edges).count == 4)
            // Cima, direita, baixo e esquerda.
            #expect(edges.map(board.isHorizontal) == [true, false, true, false])
            #expect(edges.map { board.ends(of: $0).0 } == [
                cell, GridPoint(cell.row, cell.column + 1), GridPoint(cell.row + 1, cell.column), cell,
            ])
        }
        #expect(board.edge(from: GridPoint(0, 0), .up) == nil)
        #expect(board.edge(from: GridPoint(2, 3), .right) == nil)
        #expect(LoopBoard(rows: board.rows) == board)
    }

    @Test func refusesInvalidBoards() {
        for rows in [[], [""], ["1.", "."], ["4"], ["x"], ["-"]] { #expect(LoopBoard(rows: rows) == nil, "\(rows)") }
    }
}

@Suite struct LoopStatusTests {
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
                let isSolved = LoopRules.status(of: solvedState(board, lines)).isFinished
                #expect(isSolved == solutions.contains(lines), "\(board.rows) \(lines)")
                solved += isSolved ? 1 : 0
            }
        }
        #expect(solved > 60)
    }

    @Test func analysisDescribesTheBoard() {
        let board = board("3...", "....", "..2.", "0..1")
        func analysis(lines: [Int], blocked: [Int] = []) -> LoopAnalysis {
            LoopAnalysis(of: LoopState(board: board, marks: (0..<board.edgeCount).map {
                lines.contains($0) ? .line : blocked.contains($0) ? .blocked : .empty
            })!)
        }
        let blank = analysis(lines: [])
        #expect(blank.clues == [
            GridPoint(0, 0): .pending, GridPoint(2, 2): .pending, GridPoint(3, 0): .satisfied, GridPoint(3, 3): .pending,
        ])
        #expect(!blank.isSolved && blank.closedEdges.isEmpty && blank.crowdedCorners.isEmpty)

        // Um laço em volta de uma casa, com um rabicho que sai dele.
        let square = board.edges(around: GridPoint(2, 2))
        let tail = board.edge(from: GridPoint(2, 2), .left)!
        let closed = analysis(lines: square + [tail], blocked: Array(board.edges(around: GridPoint(0, 0)).prefix(2)))
        #expect(closed.closedEdges == Set(square))
        #expect(closed.crowdedCorners == [GridPoint(2, 2)])
        #expect(closed.clues[GridPoint(2, 2)] == .tooMany)
        #expect(closed.clues[GridPoint(0, 0)] == .notEnoughRoom)
        #expect(!closed.isSolved)
    }
}

@Suite struct LoopMoveTests {
    private let start = LoopState(board: board("..", ".."))

    @Test func gestureChangesSeveralEdgesAtOnce() throws {
        let both = LoopMove(changes: [.init(edge: 0, mark: .line), .init(edge: 11, mark: .blocked)])
        let state = try #require(LoopRules.applying(both, to: start))
        #expect(state.marks[0] == .line && state.marks[11] == .blocked)
        #expect(state.marks.count { $0 == .empty } == 10)
        #expect(LoopRules.applying(LoopMove(.empty, at: 0), to: state)?.marks[0] == .empty)
        #expect(LoopRules.applying(LoopMove(.blocked, at: 0), to: state)?.marks[0] == .blocked)
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            LoopMove(changes: []), LoopMove(.empty, at: 0), LoopMove(.line, at: 12), LoopMove(.line, at: -1),
            LoopMove(changes: [.init(edge: 0, mark: .line), .init(edge: 0, mark: .blocked)]),
        ]
        for move in illegal { #expect(LoopRules.applying(move, to: start) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in LoopSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = LoopOptions(size: size, difficulty: .easy)
                let blank = try LoopRules.newGame(options: options, seed: seed)
                try checkRules(LoopRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let edges = random.shuffled(state.marks.indices).prefix(1 + random.int(below: 3))
                        let move = LoopMove(changes: edges.map { .init(edge: $0, mark: random.element(of: LoopMark.allCases)!) })
                        if LoopRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in #expect(state.board == blank.board) })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> LoopState { try JSONDecoder().decode(LoopState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"board":["2"],"marks":"-x.."}"#).marks == [.line, .blocked, .empty, .empty])
        for json in [
            #"{"board":["2"],"marks":""}"#,
            #"{"board":["2"],"marks":"....."}"#,
            #"{"board":["2"],"marks":"-o.."}"#,
            #"{"board":["4"],"marks":"...."}"#,
            #"{"board":["2","."," "],"marks":"...."}"#,
            #"{"board":[],"marks":""}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
