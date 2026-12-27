import Foundation
import NetRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct NetStatusTests {
    /// Em tabuleiros minúsculos, confere a vitória em todas as posições das peças.
    @Test func matchesTheReferenceForEveryPosition() {
        var boards = RandomBoards(seed: 6, shapes: [(1, 3), (2, 2), (2, 3), (3, 2)])
        var solved = 0
        for _ in 0..<300 {
            let (board, solutions) = boards.next()
            for code in 0..<1 << (2 * board.size.count) {
                let pieces = board.kinds.enumerated().map { $1.turned(code >> (2 * $0) & 3) }
                let isSolved = NetRules.status(of: NetState(size: board.size, pieces: pieces)!).isFinished
                #expect(isSolved == solutions.contains(pieces.map(\.rawValue)), "\(board) \(code)")
                solved += isSolved ? 1 : 0
            }
        }
        #expect(solved > 300)
    }

    @Test func analysisDescribesTheBoard() {
        // Um circuito fechado que inclui a fonte, no centro, e nunca alcança o resto.
        let analysis = NetAnalysis(of: NetState(rows: ["6c4", "395", "1a9"])!)
        #expect(analysis.loopArms.keys.sorted() == [GridPoint(0, 0), GridPoint(0, 1), GridPoint(1, 0), GridPoint(1, 1)])
        #expect(analysis.loopArms[GridPoint(0, 0)] == [NetPiece(.right), NetPiece(.down)])
        #expect(analysis.powered == [GridPoint(0, 0), GridPoint(0, 1), GridPoint(1, 0), GridPoint(1, 1)])
        #expect(!analysis.isSolved)
    }

    @Test func piecesTurn() {
        #expect(NetPiece(.up).turned() == NetPiece(.right))
        #expect(NetPiece(.up).turned(-1) == NetPiece(.left))
        #expect(NetPiece(rawValue: 5).positions.count == 2)
        #expect(NetPiece(rawValue: 7).positions.count == 4)
        #expect(NetPiece(rawValue: 15).positions.count == 1)
        for value in UInt8(1)...15 {
            let piece = NetPiece(rawValue: value)
            for quarters in -5...5 { #expect(piece.turned(quarters).kind == piece.kind) }
            #expect(piece.turned(4) == piece)
        }
    }
}

@Suite struct NetMoveTests {
    private let start = NetState(rows: ["11", "33"])!

    @Test func turnsAndLocks() throws {
        let cell = GridPoint(0, 0)
        let turned = try #require(NetRules.applying(.turn(cell, quarters: 1), to: start))
        #expect(turned.rows == ["21", "33"])
        #expect(NetRules.applying(.turn(cell, quarters: -1), to: turned) == start)

        let locked = try #require(NetRules.applying(.lock([cell, GridPoint(1, 1)], true), to: start))
        #expect(locked.isLocked(cell) && locked.isLocked(GridPoint(1, 1)) && !locked.isLocked(GridPoint(0, 1)))
        #expect(NetRules.applying(.turn(cell, quarters: 1), to: locked) == nil)
        #expect(NetRules.applying(.lock([cell, GridPoint(1, 1)], false), to: locked) == start)
    }

    @Test func rejectsMeaninglessMoves() {
        let straight = NetState(rows: ["151"].map { $0 })
        #expect(straight != nil)
        #expect(NetRules.applying(.turn(GridPoint(0, 1), quarters: 2), to: straight!) == nil)
        let illegal: [NetMove] = [
            .turn(GridPoint(0, 0), quarters: 0), .turn(GridPoint(0, 0), quarters: 4),
            .turn(GridPoint(0, 2), quarters: 1), .turn(GridPoint(-1, 0), quarters: 1),
            .turn(GridPoint(.max, .max), quarters: 1),
            .lock([], true), .lock([GridPoint(0, 0)], false), .lock([GridPoint(0, 0), GridPoint(5, 5)], true),
        ]
        for move in illegal { #expect(NetRules.applying(move, to: start) == nil, "\(move)") }
        _ = NetRules.applying(.turn(GridPoint(0, 0), quarters: .min), to: start)
    }

    @Test func followsTheMatchContract() throws {
        for size in NetSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = NetOptions(size: size, difficulty: .easy)
                let first = try NetRules.newGame(options: options, seed: seed)
                try checkRules(NetRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let cell = random.element(of: state.board.size.points)!
                        let move: NetMove = random.chance(1, in: 4)
                            ? .lock([cell], random.chance(1, in: 2)) : .turn(cell, quarters: random.int(below: 7) - 3)
                        if NetRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in
                    #expect(state.board == first.board)
                    #expect(state.pieces.map(\.kind) == first.board.kinds)
                })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> NetState { try JSONDecoder().decode(NetState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"pieces":["11","33"],"locked":[{"row":0,"column":1}]}"#).isLocked(GridPoint(0, 1)))
        for json in [
            #"{"pieces":["11","33"],"locked":[{"row":2,"column":1}]}"#,
            #"{"pieces":["11","3"],"locked":[]}"#,
            #"{"pieces":["11","3g"],"locked":[]}"#,
            #"{"pieces":["11","11"],"locked":[]}"#,
            #"{"pieces":["01","37"],"locked":[]}"#,
            #"{"pieces":[],"locked":[]}"#,
            #"{"pieces":[""],"locked":[]}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
