@testable import CanteiroRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct RulesTests {
    @Test func piecesAreAllTheShapes() {
        #expect(CanteiroPiece.all.map(\.size) == [1, 2, 3, 3] + Array(repeating: 4, count: 5) + Array(repeating: 5, count: 12))
        #expect(CanteiroStencil.all.count == 91)
        for piece in CanteiroPiece.all {
            for orientation in 0..<piece.orientationCount {
                // Quatro giros ou dois reflexos voltam ao começo.
                var turned = orientation
                for _ in 0..<4 { turned = piece.turned(turned) }
                #expect(turned == orientation && piece.flipped(piece.flipped(orientation)) == orientation)
            }
        }
    }

    /// As jogadas do gerador rápido são exatamente as que a regra, escrita casa a casa, permite.
    @Test(arguments: CanteiroRules.Table.allCases)
    func movesMatchTheRuleCellByCell(_ table: CanteiroRules.Table) throws {
        var random = SeededGenerator(seed: 5)
        var state = CanteiroState(options: .init(table: table, opponent: .person))
        let size = GridSize(rows: table.side, columns: table.side)
        for ply in 0... {
            var fast: Set<CanteiroRules.Move> = []
            state.garden.forEachSpot(state.turn) { spot in
                let isNew = fast.insert(.init(spot)).inserted
                #expect(isNew)
                return true
            }
            if ply % 9 == 0 {
                let cells = state.cells, color = state.turn
                func owner(_ point: GridPoint) -> Int? { size.contains(point) ? cells[size.index(point)] : nil }
                var slow: Set<CanteiroRules.Move> = []
                for piece in state.hand(of: color) {
                    for orientation in 0..<piece.orientationCount {
                        for origin in size.points {
                            let move = CanteiroRules.Move(piece: piece, orientation: orientation, origin: origin)
                            guard move.cells.allSatisfy({ size.contains($0) && owner($0) == nil }) else { continue }
                            let touchesSide = move.cells.contains { cell in
                                GridDirection.allCases.contains { owner(cell.moved($0)) == color }
                            }
                            let touchesCorner = move.cells.contains { cell in
                                [(-1, -1), (-1, 1), (1, -1), (1, 1)].contains {
                                    owner(GridPoint(cell.row + $0.0, cell.column + $0.1)) == color
                                }
                            }
                            let coversStart = move.cells.contains(table.starts[color])
                            let isFirst = state.hand(of: color).count == 21
                            if !touchesSide, touchesCorner || (isFirst && coversStart) { slow.insert(move) }
                        }
                    }
                }
                #expect(fast == slow)
            }
            guard let move = random.element(of: fast.sorted { ($0.piece.id, $0.orientation, $0.origin) < ($1.piece.id, $1.orientation, $1.origin) })
            else { break }
            state = try #require(CanteiroRules.applying(move, to: state))
            if state.isOver { break }
        }
        #expect(state.isOver)
    }

    @Test func followsTheContract() throws {
        for (seed, table) in CanteiroRules.Table.allCases.enumerated() {
            try checkRules(
                CanteiroRules.self, options: .init(table: table, opponent: .person), seed: UInt64(seed), maxMoves: 100,
                choose: { state, random in
                    var spots: [CanteiroGarden.Spot] = []
                    state.garden.forEachSpot(state.turn) {
                        spots.append($0)
                        return true
                    }
                    return CanteiroRules.Move(random.element(of: spots)!)
                },
                invariant: { state in
                    let used = state.planted.reduce(0) { $0 + $1.move.piece.size }
                    #expect(state.cells.count { $0 != nil } == used)
                    #expect(state.isOver || !state.plantable.isEmpty)
                })
        }
    }

    @Test func firstPieceCoversTheStart() throws {
        let state = try CanteiroRules.newGame(options: .init(opponent: .person), seed: 1)
        let single = CanteiroPiece.all[0]
        #expect(CanteiroRules.applying(.init(piece: single, orientation: 0, origin: GridPoint(10, 10)), to: state) == nil)
        #expect(CanteiroRules.applying(.init(piece: single, orientation: 0, origin: GridPoint(19, 0)), to: state) != nil)
        #expect(state.openCorners == [GridPoint(19, 0)])
        // Jogadas impossíveis são recusadas sem quebrar.
        #expect(CanteiroRules.applying(.init(piece: single, orientation: 3, origin: GridPoint(19, 0)), to: state) == nil)
        #expect(CanteiroRules.applying(.init(piece: single, orientation: 0, origin: GridPoint(-1, 0)), to: state) == nil)
    }

    @Test func scoring() throws {
        let four = CanteiroState(options: .init(table: .four, opponent: .person))
        #expect((0..<4).map(four.score(ofSeat:)) == [-89, -89, -89, -89])
        let pairs = CanteiroState(options: .init(table: .pairs, opponent: .person))
        #expect(pairs.score(ofSeat: 1) == -178 && pairs.score(ofSeat: 3) == -178)
        let two = CanteiroState(options: .init(table: .twoColors, opponent: .person))
        #expect(two.score(ofSeat: 0) == -178)
        #expect(CanteiroRules.Table.twoColors.seat(of: 2) == 0 && CanteiroRules.Table.twoColors.seat(of: 3) == 1)
        #expect(CanteiroRules.seatToMove(in: four) == Seat(0) && four.winners == nil)
    }
}
