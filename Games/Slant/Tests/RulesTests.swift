import Foundation
import SlantRules
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> SlantBoard { SlantBoard(rows: rows)! }

@Suite struct SlantStatusTests {
    /// Em tabuleiros minúsculos, confere a vitória e os laços em todos os preenchimentos.
    @Test func matchesTheReferenceForEveryFilling() {
        var boards = RandomBoards(seed: 6, shapes: [(1, 3), (2, 2), (2, 3), (3, 3)])
        var solved = 0
        for _ in 0..<60 {
            let (board, solutions) = boards.next()
            for mask in 0..<UInt32(1) << UInt32(board.size.count) {
                let slopes = (0..<board.size.count).map { BruteForce.slope(mask, $0) }
                let isSolved = SlantRules.status(of: SlantState(board: board, slopes: slopes)!).isFinished
                #expect(isSolved == solutions.contains(mask), "\(board.rows) \(mask)")
                solved += isSolved ? 1 : 0
            }
        }
        #expect(solved > 60)
    }

    @Test func analysisDescribesTheBoard() {
        // Um losango fechado nas quatro primeiras casas, com um ramo que sai dele.
        let state = SlantState(
            board: board("0..2", "....", "1.4.", "...."),
            slopes: [.rising, .falling, .falling, .falling, .rising, nil, nil, nil, nil])!
        let analysis = SlantAnalysis(of: state)
        #expect(analysis.loopCells == [GridPoint(0, 0), GridPoint(0, 1), GridPoint(1, 0), GridPoint(1, 1)])
        #expect(analysis.clues == [
            GridPoint(0, 0): .satisfied, GridPoint(0, 3): .notEnoughRoom,
            GridPoint(2, 0): .pending, GridPoint(2, 2): .notEnoughRoom,
        ])
        #expect(analysis.emptyCount == 4)
        #expect(!analysis.isSolved)

        let crowded = SlantAnalysis(of: SlantState(board: board("0.", ".."), slopes: [.falling])!)
        #expect(crowded.clues == [GridPoint(0, 0): .tooMany])
    }
}

@Suite struct SlantMoveTests {
    private let start = SlantState(board: board("...", ".1.", "..."))

    @Test func gestureChangesSeveralCellsAtOnce() throws {
        let both = SlantMove(changes: [
            .init(cell: GridPoint(0, 0), slope: .falling), .init(cell: GridPoint(0, 1), slope: .rising),
        ])
        let state = try #require(SlantRules.applying(both, to: start))
        #expect(state.slopes == [.falling, .rising, nil, nil])
        #expect(SlantRules.applying(SlantMove(nil, at: GridPoint(0, 0)), to: state)?.slopes == [nil, .rising, nil, nil])
        #expect(SlantRules.applying(SlantMove(.rising, at: GridPoint(0, 0)), to: state)?.slopes == [.rising, .rising, nil, nil])
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            SlantMove(changes: []),
            SlantMove(nil, at: GridPoint(0, 0)),
            SlantMove(.falling, at: GridPoint(0, 2)),
            SlantMove(.falling, at: GridPoint(-1, 0)),
            SlantMove(.falling, at: GridPoint(.max, .max)),
            SlantMove(changes: [
                .init(cell: GridPoint(0, 0), slope: .falling), .init(cell: GridPoint(0, 0), slope: .rising),
            ]),
        ]
        for move in illegal { #expect(SlantRules.applying(move, to: start) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in SlantSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = SlantOptions(size: size, difficulty: .easy)
                let blank = try SlantRules.newGame(options: options, seed: seed)
                try checkRules(SlantRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let cells = random.shuffled(state.board.size.points).prefix(1 + random.int(below: 3))
                        let move = SlantMove(changes: cells.map {
                            .init(cell: $0, slope: random.element(of: [nil, .falling, .rising])!)
                        })
                        if SlantRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in #expect(state.board == blank.board) })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> SlantState { try JSONDecoder().decode(SlantState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"board":["1.",".."],"slopes":["rising"]}"#).slopes == [.rising])
        for json in [
            #"{"board":["1.",".."],"slopes":[]}"#,
            #"{"board":["1.",".."],"slopes":["rising",null]}"#,
            #"{"board":["1.",".."],"slopes":["up"]}"#,
            #"{"board":["5.",".."],"slopes":[null]}"#,
            #"{"board":["1.","."],"slopes":[null]}"#,
            #"{"board":[".."],"slopes":[]}"#,
            #"{"board":[],"slopes":[]}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
