import AkariRules
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> AkariBoard { AkariBoard(rows: rows)! }

@Suite struct AkariStatusTests {
    /// Em tabuleiros minúsculos, confere a vitória em todas as disposições possíveis de lâmpadas.
    @Test func matchesTheReferenceForEveryArrangement() {
        var boards = RandomBoards(seed: 6)
        var solved = 0
        for _ in 0..<150 {
            let board = boards.next(rows: 1...4, columns: 1...5, maxWhite: 9)
            let brute = BruteForce(board)
            for subset in 0..<(1 << brute.white.count) {
                let lamps = brute.white.enumerated().filter { subset >> $0.offset & 1 == 1 }
                    .map { board.size.point($0.element) }
                let isSolved = AkariRules.status(of: AkariState(board: board, lamps: lamps)).isFinished
                #expect(isSolved == brute.isSolution(brute.mask(lamps)), "\(board.rows) \(lamps)")
                solved += isSolved ? 1 : 0
            }
        }
        #expect(solved > 100)
    }

    @Test func onlyTheSolutionWins() throws {
        for difficulty in AkariDifficulty.allCases {
            let board = try AkariRules.newGame(options: AkariOptions(size: .medium, difficulty: difficulty), seed: 3).board
            let lamps = try #require(uniqueSolution(of: board))
            let others = board.size.points.filter { board.isWhite($0) && !lamps.contains($0) }
            #expect(AkariRules.status(of: AkariState(board: board)) == .playing)
            #expect(AkariRules.status(of: AkariState(board: board, lamps: lamps)) == .finished(.solved))
            #expect(AkariRules.status(of: AkariState(board: board, lamps: lamps, crosses: others)) == .finished(.solved))
            #expect(AkariRules.status(of: AkariState(board: board, crosses: others)) == .playing)
            for lamp in lamps {
                #expect(AkariRules.status(of: AkariState(board: board, lamps: lamps.filter { $0 != lamp })) == .playing)
            }
            for cell in others {
                #expect(AkariRules.status(of: AkariState(board: board, lamps: lamps + [cell])) == .playing)
            }
        }
    }

    @Test func analysisDescribesTheBoard() {
        let board = board("..1", ".#.", "2..")
        let state = AkariState(board: board, lamps: [GridPoint(0, 0), GridPoint(1, 0)], crosses: [GridPoint(2, 1)])
        let analysis = AkariAnalysis(of: state)
        #expect(analysis.lit == [GridPoint(0, 0), GridPoint(0, 1), GridPoint(1, 0)])
        #expect(analysis.conflictingLamps == [GridPoint(0, 0), GridPoint(1, 0)])
        // (0, 1) está iluminada, mas (1, 2) continua livre. O 2 perdeu uma vizinha para o ×.
        #expect(analysis.clues == [GridPoint(0, 2): .pending, GridPoint(2, 0): .notEnoughRoom])
        #expect(!analysis.isSolved)

        let crowded = AkariAnalysis(of: AkariState(board: board, lamps: [GridPoint(0, 1), GridPoint(1, 2)]))
        #expect(crowded.clues[GridPoint(0, 2)] == .tooManyLamps)
        let exact = AkariAnalysis(of: AkariState(board: board, lamps: [GridPoint(0, 1)]))
        #expect(exact.clues[GridPoint(0, 2)] == .satisfied)
    }
}

@Suite struct AkariMoveTests {
    private let start = AkariState(board: board("..1", ".#.", "2.."))

    @Test func gestureChangesSeveralCellsAtOnce() throws {
        let painted = try #require(AkariRules.applying(AkariMove(.cross, at: [GridPoint(0, 0), GridPoint(0, 1)]), to: start))
        #expect(painted == AkariState(board: start.board, crosses: [GridPoint(0, 0), GridPoint(0, 1)]))
        // Passar de novo por uma casa já marcada não invalida o gesto.
        #expect(AkariRules.applying(AkariMove(.cross, at: [GridPoint(0, 1), GridPoint(1, 0)]), to: painted) != nil)
        #expect(AkariRules.applying(AkariMove(.empty, at: [GridPoint(0, 0), GridPoint(0, 1)]), to: painted) == start)
    }

    @Test func conflictingLampIsAllowed() {
        let state = AkariState(board: start.board, lamps: [GridPoint(0, 0)])
        #expect(AkariRules.applying(AkariMove(.lamp, at: [GridPoint(0, 1)]), to: state) != nil)
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            AkariMove(changes: []),
            AkariMove(.empty, at: [GridPoint(0, 0)]),
            AkariMove(.lamp, at: [GridPoint(1, 1)]),
            AkariMove(.lamp, at: [GridPoint(0, 2)]),
            AkariMove(.lamp, at: [GridPoint(0, 0), GridPoint(1, 1)]),
            AkariMove(.lamp, at: [GridPoint(0, 0), GridPoint(0, 0)]),
            AkariMove(.lamp, at: [GridPoint(0, 3)]),
            AkariMove(.lamp, at: [GridPoint(-1, 0)]),
            AkariMove(.lamp, at: [GridPoint(.max, .max)]),
        ]
        for move in illegal { #expect(AkariRules.applying(move, to: start) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in AkariSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = AkariOptions(size: size, difficulty: .easy)
                let blank = try AkariRules.newGame(options: options, seed: seed)
                try checkRules(AkariRules.self, options: options, seed: seed, choose: { state, random in
                    let white = state.board.size.points.filter(state.board.isWhite)
                    while true {
                        let cells = random.shuffled(white).prefix(1 + random.int(below: 5))
                        let move = AkariMove(changes: cells.map {
                            .init(cell: $0, mark: random.element(of: [.empty, .lamp, .cross])!)
                        })
                        if AkariRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in
                    #expect(state.board == blank.board)
                    #expect(state.board.size.points.allSatisfy { state.board.isWhite($0) || state[$0] == .empty })
                })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> AkariState { try JSONDecoder().decode(AkariState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"board":[".#"],"marks":["lamp","empty"]}"#).lamps == [GridPoint(0, 0)])
        for json in [
            #"{"board":[".#"],"marks":["lamp"]}"#,
            #"{"board":[".#"],"marks":["empty","lamp"]}"#,
            #"{"board":[".#","."],"marks":["empty","empty","empty"]}"#,
            #"{"board":[".5"],"marks":["empty","empty"]}"#,
            #"{"board":[],"marks":[]}"#,
            #"{"board":[""],"marks":[]}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
