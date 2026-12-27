@testable import GoRules
import SuiteCore
import SuiteTestSupport
import Testing

private func board(_ rows: String...) -> GoBoard {
    let side = rows.count
    return GoBoard(rows.joined(separator: "\n")) ?? { fatalError("tabuleiro de \(side) linhas inválido") }()
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<9 as Range<UInt64> {
            let side = GoRules.sides[Int(seed) % 3]
            let options = GoRules.Options(side: side, handicap: seed % 2 == 0 ? 0 : 3, opponent: .person)
            try checkRules(
                GoRules.self, options: options, seed: seed, maxMoves: 260,
                choose: { state, random in
                    if state.phase == .counting {
                        let stone = state.board.size.points.first { state.board.color(at: $0) != nil }
                        return random.element(of: [.accept, .resume] + (stone.map { [.toggleDead($0)] } ?? []))
                    }
                    // Mais perto do fim, passar fica comum.
                    if random.chance(1, in: 25) { return .pass }
                    for _ in 0..<40 {
                        let point = GridPoint(random.int(below: side), random.int(below: side))
                        if state.canPlay(at: point) { return .play(point) }
                    }
                    return .pass
                },
                invariant: { state in
                    // Nenhum grupo fica sem liberdades.
                    if state.moveCount % 10 == 0 {
                        for point in state.board.size.points where state.board.color(at: point) != nil {
                            #expect(state.board.liberties(of: state.board.group(at: point)) > 0)
                        }
                    }
                    #expect(Set(state.seen).count == state.seen.count)
                })
        }
    }

    @Test func capturesAndSuicide() throws {
        let start = board(
            ".XO......",
            "XOO......",
            "O........",
            ".........",
            ".........",
            ".........",
            ".........",
            ".......OO",
            ".......O.")
        // No canto de cima, as brancas capturam as duas pretas ao fechar a última liberdade delas.
        let capture = try #require(start.playing(.white, at: GridPoint(0, 0)))
        #expect(Set(capture.captured) == [GridPoint(0, 1), GridPoint(1, 0)])
        // As pretas ligam as pedras no mesmo ponto, mas o grupo ficaria sem liberdades.
        #expect(start.playing(.black, at: GridPoint(0, 0)) == nil)
        // No olho de baixo, suicídio para as pretas e jogada legal para as brancas.
        #expect(start.playing(.black, at: GridPoint(8, 8)) == nil)
        #expect(start.playing(.white, at: GridPoint(8, 8)) != nil)
    }

    @Test func koCannotBeRetakenAtOnce() throws {
        let start = board(
            ".........",
            "..XO.....",
            ".X.XO....",
            "..XO.....",
            ".........",
            ".........",
            ".........",
            ".........",
            ".........")
        var state = GoState(board: start, turn: .white)
        state = try #require(GoRules.applying(.play(GridPoint(2, 2)), to: state))
        #expect(state.captures == [0, 1])
        #expect(GoRules.applying(.play(GridPoint(2, 3)), to: state) == nil)
        #expect(state.isRepetition(at: GridPoint(2, 3)))
        // Depois de uma troca em outro lugar, retomar é legal.
        state = try #require(GoRules.applying(.play(GridPoint(8, 8)), to: state))
        state = try #require(GoRules.applying(.play(GridPoint(8, 0)), to: state))
        state = try #require(GoRules.applying(.play(GridPoint(2, 3)), to: state))
        #expect(state.captures == [1, 1])
    }

    @Test func countsAreaWithDeadStones() throws {
        let finished = board(
            "..X.XO...",
            "X.XXXOO.O",
            ".XOXO.OO.",
            "XXXXOO.O.",
            "OOOOO.OOO",
            ".O.X.OX.O",
            "O.OOOO.O.",
            "OOX.O.OOO",
            ".O..O.O..")
        var state = GoState(board: finished, turn: .black)
        state = try #require(GoRules.applying(.pass, to: state))
        #expect(state.phase == .playing && state.passed == .black)
        state = try #require(GoRules.applying(.pass, to: state))
        #expect(state.phase == .counting)
        // A branca dentro do canto preto e as pretas soltas no território branco estão mortas.
        let black: Set = [GridPoint(5, 3), GridPoint(5, 6), GridPoint(7, 2)]
        #expect(state.dead == black.union([GridPoint(2, 2)]))
        // Pretas: 18 pontos. Brancas: 63 e o komi de 7,5.
        #expect(state.score.black == 36 && state.score.white == 141)
        let revived = try #require(GoRules.applying(.toggleDead(GridPoint(2, 2)), to: state))
        #expect(revived.dead == black && revived.score.black == 34)
        let resumed = try #require(GoRules.applying(.resume, to: revived))
        #expect(resumed.phase == .playing && resumed.dead.isEmpty && resumed.canPlay(at: GridPoint(0, 6)))
        let done = try #require(GoRules.applying(.accept, to: state))
        #expect(GoRules.status(of: done) == .finished(.won(by: [Seat(1)])))
    }

    @Test func handicapStones() throws {
        for side in GoRules.sides {
            for count in 2...GoRules.maxHandicap(side: side) {
                let state = try GoRules.newGame(options: .init(side: side, handicap: count, opponent: .person), seed: 1)
                #expect(state.board.count(of: .black) == count && state.turn == .white && state.komi == 1)
                #expect(Set(GoRules.handicapPoints(side: side, count: count)).isSubset(of: GoRules.starPoints(side: side)))
            }
        }
        #expect(throws: GoRules.InvalidOptions.self) { try GoRules.newGame(options: .init(handicap: 1), seed: 1) }
        #expect(throws: GoRules.InvalidOptions.self) { try GoRules.newGame(options: .init(handicap: 6), seed: 1) }
    }

    @Test func resigning() throws {
        let state = try GoRules.newGame(options: .init(opponent: .person), seed: 1)
        let end = try #require(GoRules.applying(.resign, to: state))
        #expect(end.winner == .white && end.resigned == .black)
    }
}
