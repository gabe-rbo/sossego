import Foundation
import GalaxiesRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct GalaxiesStatusTests {
    /// Em tabuleiros minúsculos, confere a vitória em todas as posições que cobrem o tabuleiro.
    @Test func matchesTheReferenceForEveryCovering() {
        var boards = RandomBoards(seed: 6, shapes: [(3, 4), (4, 4)])
        var (solved, unsolved) = (0, 0)
        for _ in 0..<500 {
            let (board, solutions) = boards.nextTricky()
            var found: Set<[Int]> = []
            func fill(_ state: GalaxiesState) {
                guard let cell = board.size.points.first(where: { state[$0] == nil }) else {
                    let isSolved = GalaxiesRules.status(of: state).isFinished
                    if isSolved { found.insert(state.owners.compactMap(\.self)) } else { unsolved += 1 }
                    return
                }
                for galaxy in board.dots.indices {
                    let mirror = board.mirror(cell, in: galaxy)
                    guard board.size.contains(mirror), state[mirror] == nil,
                          let next = GalaxiesRules.applying(GalaxiesMove(galaxy, cells: [cell]), to: state)
                    else { continue }
                    fill(next)
                }
            }
            fill(GalaxiesState(board: board))
            #expect(found == Set(solutions), "\(board.rows)")
            solved += found.count
        }
        #expect(solved > 100)
        print("Galaxies, coberturas:", solved, "certas e", unsolved, "com galáxia partida")
        #expect(unsolved > 20)
    }

    @Test func analysisDescribesTheBoard() throws {
        // Três pontos em uma fileira de sete casas: no meio da primeira, no da quarta e no da última.
        let start = GalaxiesState(board: GalaxiesBoard(rows: ["o.....o.....o"])!)
        #expect(GalaxiesAnalysis(of: start).emptyCount == 4)
        #expect(GalaxiesAnalysis(of: start).closedGalaxies.isEmpty)
        let ends = try #require(GalaxiesRules.applying(GalaxiesMove(1, cells: [GridPoint(0, 1)]), to: start))
        #expect(ends.owners == [0, 1, nil, 1, nil, 1, 2])
        #expect(GalaxiesAnalysis(of: ends).strandedCells.isEmpty, "ainda dá para ligar as pontas ao ponto")
        #expect(GalaxiesAnalysis(of: ends).closedGalaxies == [0, 2])
        let all = try #require(GalaxiesRules.applying(GalaxiesMove(1, cells: [GridPoint(0, 2)]), to: ends))
        #expect(GalaxiesAnalysis(of: all).isSolved)

        // Uma casa fixa de outra galáxia não pode ser tomada.
        let row = GalaxiesState(board: GalaxiesBoard(rows: ["o.o.o"])!)
        #expect(GalaxiesRules.applying(GalaxiesMove(1, cells: [GridPoint(0, 0)]), to: row) == nil)
    }

    @Test func strandedCellsHaveNoWayBack() throws {
        // A galáxia do meio pega dois cantos opostos, e as dos lados fecham a passagem até eles.
        let board = try #require(GalaxiesBoard(rows: ["..o..", ".....", "..o..", ".....", "..o.."]))
        let corner = GridPoint(0, 0)
        let open = try #require(GalaxiesRules.applying(GalaxiesMove(1, cells: [corner]), to: GalaxiesState(board: board)))
        #expect(open[GridPoint(2, 2)] == 1)
        #expect(GalaxiesAnalysis(of: open).strandedCells.isEmpty)
        let line = try #require(GalaxiesBoard(rows: [".......", ".......", "o.....o", ".......", "...o..."]))
        #expect(GalaxiesAnalysis(of: GalaxiesState(board: line)).strandedCells.isEmpty)

        // Fileira de sete: o ponto do meio com as pontas, e dois dominós que barram o caminho.
        let wall = try #require(GalaxiesBoard(rows: ["...o..o..o..."]))
        let blocked = try #require(GalaxiesRules.applying(GalaxiesMove(1, cells: [corner]), to: GalaxiesState(board: wall)))
        #expect(GalaxiesAnalysis(of: blocked).strandedCells == [corner, GridPoint(0, 6)])
    }
}

@Suite struct GalaxiesMoveTests {
    private let start = GalaxiesState(board: GalaxiesBoard(rows: ["......o", ".......", "..o....", ".......", "......."])!)

    @Test func cellsMoveInPairs() throws {
        #expect(start[GridPoint(0, 3)] == 0)
        #expect(start[GridPoint(1, 1)] == 1)
        let two = try #require(GalaxiesRules.applying(GalaxiesMove(1, cells: [GridPoint(1, 0), GridPoint(0, 0)]), to: start))
        #expect([GridPoint(1, 0), GridPoint(1, 2), GridPoint(0, 0), GridPoint(2, 2)].allSatisfy { two[$0] == 1 })
        // Soltar uma casa solta a oposta, e só ela.
        let one = try #require(GalaxiesRules.applying(GalaxiesMove(nil, cells: [GridPoint(2, 2)]), to: two))
        #expect(one.owners.count { $0 == 1 } == 3)
        #expect(one[GridPoint(0, 0)] == nil)
    }

    @Test func rejectsMeaninglessMoves() {
        let illegal = [
            GalaxiesMove(1, cells: []),
            GalaxiesMove(nil, cells: [GridPoint(0, 0)]),
            GalaxiesMove(nil, cells: [GridPoint(1, 1)]),
            GalaxiesMove(1, cells: [GridPoint(1, 1)]),
            GalaxiesMove(1, cells: [GridPoint(1, 3)]),
            GalaxiesMove(1, cells: [GridPoint(0, 3)]),
            GalaxiesMove(0, cells: [GridPoint(0, 2)]),
            GalaxiesMove(5, cells: [GridPoint(0, 0)]),
            GalaxiesMove(-1, cells: [GridPoint(0, 0)]),
            GalaxiesMove(1, cells: [GridPoint(-1, 0)]),
            GalaxiesMove(1, cells: [GridPoint(0, 0), GridPoint(0, 0)]),
        ]
        for move in illegal { #expect(GalaxiesRules.applying(move, to: start) == nil, "\(move)") }
    }

    @Test func followsTheMatchContract() throws {
        for size in GalaxiesSize.allCases {
            for seed in UInt64(0)..<3 {
                let options = GalaxiesOptions(size: size, difficulty: .easy)
                let blank = try GalaxiesRules.newGame(options: options, seed: seed)
                try checkRules(GalaxiesRules.self, options: options, seed: seed, choose: { state, random in
                    while true {
                        let galaxy = random.chance(1, in: 4) ? nil : random.int(below: state.board.dots.count)
                        let cells = random.shuffled(state.board.size.points.filter { cell in
                            galaxy.map { state.canClaim(cell, for: $0) } ?? !state.isCore(cell)
                        }).prefix(1 + random.int(below: 3))
                        let move = GalaxiesMove(galaxy, cells: Array(cells))
                        if GalaxiesRules.applying(move, to: state) != nil { return move }
                    }
                }, invariant: { state in
                    #expect(state.board == blank.board)
                    // Refazer pela inicialização confere a simetria e as casas fixas.
                    #expect(GalaxiesState(board: state.board, owners: state.owners) == state)
                })
            }
        }
    }

    @Test func refusesCorruptedSaves() throws {
        func decode(_ json: String) throws -> GalaxiesState {
            try JSONDecoder().decode(GalaxiesState.self, from: Data(json.utf8))
        }
        #expect(try decode(#"{"board":["..o.."],"owners":[0,0,0]}"#).owners == [0, 0, 0])
        for json in [
            #"{"board":["..o.."],"owners":[0,0]}"#,
            #"{"board":["..o.."],"owners":[0,0,null]}"#,
            #"{"board":["..o.."],"owners":[null,null,null]}"#,
            #"{"board":["..o.."],"owners":[1,0,1]}"#,
            #"{"board":["....."],"owners":[null,null,null]}"#,
            #"{"board":[],"owners":[]}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }
}
