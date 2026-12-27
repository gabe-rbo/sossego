import BridgesRules
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> BridgesBoard { BridgesBoard(rows: rows)! }

@Suite struct BridgesBoardTests {
    @Test func linksJoinIslandsThatSeeEachOther() {
        let board = board("2.1.", ".1.2", "3..3")
        #expect(board.islands == [GridPoint(0, 0), GridPoint(0, 2), GridPoint(1, 1), GridPoint(1, 3), GridPoint(2, 0), GridPoint(2, 3)])
        // Por ilha, primeiro à direita e depois abaixo.
        #expect(board.links.map(\.start) == [GridPoint(0, 0), GridPoint(0, 0), GridPoint(1, 1), GridPoint(1, 3), GridPoint(2, 0)])
        #expect(board.links.map(\.end) == [GridPoint(0, 2), GridPoint(2, 0), GridPoint(1, 3), GridPoint(2, 3), GridPoint(2, 3)])
        #expect(board.links[4].water == [GridPoint(2, 1), GridPoint(2, 2)])
        #expect(board.links[3].water.isEmpty)
        #expect(board.links(of: GridPoint(0, 0)) == [0, 1])
        #expect(board.link(from: GridPoint(0, 2), .left) == 0)
        #expect(board.link(from: GridPoint(0, 2), .down) == nil)
        #expect(board.link(from: GridPoint(0, 1), .left) == nil)
        #expect(board.crossings.allSatisfy { $0.isEmpty })
        #expect(BridgesBoard(rows: board.rows) == board)
    }

    @Test func crossingsGoBothWays() {
        let board = board(".1.", "1.1", ".1.")
        #expect(board.links.count == 2)
        #expect(board.crossings == [[1], [0]])
    }

    @Test func refusesInvalidBoards() {
        for rows in [[], [""], ["1"], ["1.", "."], ["9.1"], ["0.1"], ["x.1"], ["..", ".."], ["1.."]] {
            #expect(BridgesBoard(rows: rows) == nil, "\(rows)")
        }
    }
}

@Suite struct BridgesStatusTests {
    /// Em tabuleiros pequenos, confere a vitória em todas as combinações de pontes permitidas.
    @Test func matchesTheReferenceForEveryPosition() {
        var boards = RandomBoards(seed: 6, mostLinks: 6)
        var solved = 0
        for _ in 0..<250 {
            let (board, solutions) = boards.next()
            var bridges = Array(repeating: 0, count: board.links.count)
            func check(from link: Int) {
                guard link < bridges.count else {
                    // Uma ligação sem ponte pode ter × ou não, sem diferença.
                    let marks = bridges.enumerated().map { $1 == 0 && $0 % 2 == 0 ? .blocked : BridgesMark(bridges: $1) }
                    guard let state = BridgesState(board: board, marks: marks) else {
                        #expect(!solutions.contains(bridges))
                        return
                    }
                    let isSolved = BridgesRules.status(of: state).isFinished
                    #expect(isSolved == solutions.contains(bridges), "\(board.rows) \(bridges)")
                    solved += isSolved ? 1 : 0
                    return
                }
                for value in 0...2 {
                    bridges[link] = value
                    check(from: link + 1)
                }
                bridges[link] = 0
            }
            check(from: 0)
        }
        #expect(solved > 60)
    }

    @Test func analysisDescribesTheBoard() {
        // Ligações: 0 em cima, 1 à esquerda, 2 à direita, 3 embaixo.
        let square = board("1.1", "...", "2.3")
        func analysis(_ marks: [BridgesMark]) -> BridgesAnalysis { BridgesAnalysis(of: BridgesState(board: square, marks: marks)!) }
        let corners = (GridPoint(0, 0), GridPoint(0, 2), GridPoint(2, 0), GridPoint(2, 2))

        let blank = analysis([.empty, .empty, .empty, .empty])
        #expect(blank.islands.values.allSatisfy { $0 == .pending })
        #expect(blank.isolated.isEmpty && !blank.isSolved)

        let pair = analysis([.single, .empty, .empty, .blocked])
        #expect(pair.islands == [corners.0: .satisfied, corners.1: .satisfied, corners.2: .pending, corners.3: .notEnoughRoom])
        #expect(pair.isolated == [corners.0, corners.1])

        #expect(analysis([.empty, .double, .empty, .empty]).islands[corners.0] == .tooMany)
        let solved = analysis([.empty, .empty, .single, .double])
        #expect(solved.islands[corners.0] == .pending && !solved.isSolved)
        #expect(BridgesAnalysis(of: BridgesState(board: board("2.2"), marks: [.double])!).isSolved)

        // Uma ponte tira o lugar das que a cruzam.
        let cross = BridgesState(board: board(".1.", "1.1", ".1."), marks: [.empty, .single])!
        #expect(BridgesAnalysis(of: cross).islands[GridPoint(0, 1)] == .notEnoughRoom || BridgesAnalysis(of: cross).islands[GridPoint(1, 0)] == .notEnoughRoom)
    }
}

@Suite struct BridgesMoveTests {
    private let cross = BridgesState(board: board(".1.", "1.1", ".1."))
    private let square = BridgesState(board: board("2.2", "...", "2.2"))

    @Test func gestureChangesSeveralLinksAtOnce() throws {
        let both = BridgesMove(changes: [.init(link: 0, mark: .double), .init(link: 3, mark: .blocked)])
        let state = try #require(BridgesRules.applying(both, to: square))
        #expect(state.marks == [.double, .empty, .empty, .blocked])
        #expect(BridgesRules.applying(BridgesMove(.single, at: 0), to: state)?.marks[0] == .single)
        #expect(BridgesRules.applying(BridgesMove(.empty, at: 3), to: state)?.marks[3] == .empty)
    }

    @Test func bridgesNeverCross() throws {
        let state = try #require(BridgesRules.applying(BridgesMove(.single, at: 0), to: cross))
        #expect(state.isCrossed(1) && !state.isCrossed(0))
        #expect(BridgesRules.applying(BridgesMove(.single, at: 1), to: state) == nil)
        #expect(BridgesRules.applying(BridgesMove(.blocked, at: 1), to: state) != nil)
        // Trocar uma pela outra no mesmo gesto pode.
        let swap = BridgesMove(changes: [.init(link: 1, mark: .double), .init(link: 0, mark: .empty)])
        #expect(BridgesRules.applying(swap, to: state)?.marks == [.empty, .double])
        #expect(BridgesState(board: cross.board, marks: [.single, .single]) == nil)
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            BridgesMove(changes: []), BridgesMove(.empty, at: 0), BridgesMove(.single, at: 4), BridgesMove(.single, at: -1),
            BridgesMove(changes: [.init(link: 0, mark: .single), .init(link: 0, mark: .double)]),
        ]
        for move in illegal { #expect(BridgesRules.applying(move, to: square) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in BridgesSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = BridgesOptions(size: size, difficulty: .easy)
                let blank = try BridgesRules.newGame(options: options, seed: seed)
                try checkRules(BridgesRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let links = random.shuffled(state.marks.indices).prefix(1 + random.int(below: 3))
                        let move = BridgesMove(changes: links.map {
                            .init(link: $0, mark: random.element(of: BridgesMark.allCases)!)
                        })
                        if BridgesRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in
                    #expect(state.board == blank.board)
                    #expect(BridgesState(board: state.board, marks: state.marks) == state, "há pontes cruzadas")
                })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> BridgesState { try JSONDecoder().decode(BridgesState.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"board":["2.1"],"marks":"x"}"#).marks == [.blocked])
        for json in [
            #"{"board":["2.1"],"marks":""}"#,
            #"{"board":["2.1"],"marks":"00"}"#,
            #"{"board":["2.1"],"marks":"3"}"#,
            #"{"board":["9.1"],"marks":"0"}"#,
            #"{"board":["2.1","."],"marks":"0"}"#,
            #"{"board":[".1.","1.1",".1."],"marks":"11"}"#,
            #"{"board":[],"marks":""}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
