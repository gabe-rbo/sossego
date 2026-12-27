@testable import GoRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// O tabuleiro rápido da busca segue as mesmas regras que o simples, lance a lance.
    @Test(arguments: GoRules.sides)
    func fastBoardAgreesWithTheRules(_ side: Int) {
        for seed in 1...3 as ClosedRange<UInt64> {
            var state = GoState(board: GoBoard(side: side), turn: .black)
            let sim = GoSim(side: side)
            var dice = GoDice(seed: seed &* 77)
            for ply in 0..<side * side * 2 {
                var open: [GridPoint] = []
                for point in state.board.size.points {
                    let placed = state.board.playing(state.turn, at: point), index = sim.index(point)
                    // O ko simples é a única jogada que `GoBoard` aceita e `GoSim` não.
                    #expect(sim.isLegal(index, sim.turn) == (placed != nil && index != sim.ko))
                    guard let placed, index != sim.ko else { continue }
                    if ply % 7 == 0 {
                        let left = placed.board.liberties(of: placed.board.group(at: point))
                        #expect(sim.isSelfAtari(index, sim.turn) == (left < 2 && placed.captured.isEmpty))
                    }
                    if state.canPlay(at: point) { open.append(point) }
                }
                guard !open.isEmpty else { break }
                let point = open[dice.int(below: open.count)]
                state = GoRules.applying(.play(point), to: state)!
                sim.play(sim.index(point))
                let isSame = state.board.size.points.allSatisfy {
                    (state.board.color(at: $0)?.rawValue ?? 0) == sim.color[sim.index($0)]
                }
                #expect(isSame)
            }
        }
    }

    @Test func shapesHaveNoOrientation() {
        for code in stride(from: 0, to: 1 << 16, by: 37) {
            let turned = GoShapes.symmetries(code)
            #expect(turned.contains(code))
            #expect(Set(turned.map { GoShapes.ids.table[$0] }).count == 1)
            #expect(Set(turned.map { GoShapes.isUrgent[$0] }).count == 1)
            #expect(GoShapes.swapped(GoShapes.swapped(code)) == code)
        }
    }

    private func move(_ level: ComputerLevel, _ state: GoState, seed: UInt64 = 1) throws -> GoRules.Move {
        var random = SeededGenerator(seed: seed)
        return try GoComputer(level: level).chooseMove(from: state, seat: state.turn.seat, random: &random)
    }

    @Test(arguments: [ComputerLevel.forte, .mestre])
    func savesAndCaptures(_ level: ComputerLevel) throws {
        // Cinco pretas estão com uma liberdade só; quem joga ali decide a partida.
        let board = try #require(GoBoard("""
            .........
            ...O.....
            ..OXO....
            ..OXO....
            ..OXO....
            ..OXO....
            ..OXO....
            ...X.X...
            ..XX.XX..
            """))
        var cut = board
        cut.set(GridPoint(7, 3), nil)
        cut.set(GridPoint(8, 3), nil)
        for turn in GoColor.allCases {
            #expect(try move(level, GoState(board: cut, turn: turn)) == .play(GridPoint(7, 3)))
        }
    }

    /// Com tudo decidido, passa em vez de encher o próprio território, e aceita a vitória quando o outro passa.
    @Test func passesWhenSettled() throws {
        let finished = try #require(GoBoard("""
            .X.XO.O..
            X.XXO..O.
            .XXXO.O..
            XXXXOO.O.
            XX.XXOOOO
            .XXXXO.O.
            X.XXOOO.O
            .XXXO.O..
            X.X.XOO.O
            """))
        for turn in GoColor.allCases {
            #expect(try move(.forte, GoState(board: finished, turn: turn)) == .pass)
        }
        let passed = try #require(GoRules.applying(.pass, to: GoState(board: finished, turn: .black)))
        #expect(try move(.casual, passed) == .pass)
    }

    /// Passar no começo não acaba a partida: o computador continua jogando.
    @Test func keepsPlayingAfterAnEarlyPass() throws {
        var state = GoState(board: GoBoard(side: 9), turn: .black)
        for next in [GoRules.Move.play(GridPoint(4, 4)), .play(GridPoint(2, 6)), .pass] {
            state = try #require(GoRules.applying(next, to: state))
        }
        for level in ComputerLevel.allCases { #expect(try move(level, state) != .pass) }
    }

    /// Cada nível vence o anterior na maior parte das partidas, trocando as cores.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let games = stronger == .mestre ? 4 : stronger == .forte ? 8 : 24
        var wins = 0
        for game in 0..<games {
            let strong: GoColor = game % 2 == 0 ? .black : .white
            var random = SeededGenerator(seed: UInt64(game))
            var state = try GoRules.newGame(options: .init(opponent: .person), seed: 1)
            while state.phase != .over, state.moveCount < 200 {
                let level = state.turn == strong ? stronger : weaker
                let next = try GoComputer(level: level).chooseMove(from: state, seat: state.turn.seat, random: &random)
                state = try #require(GoRules.applying(next, to: state), "\(next) não é legal")
            }
            let score = state.score
            let winner = state.winner ?? (score.black > score.white ? .black : .white)
            if winner == strong { wins += 1 }
        }
        print("torneio: \(stronger.name) venceu \(wins) de \(games) contra \(weaker.name)")
        #expect(wins * 2 > games)
    }
}
