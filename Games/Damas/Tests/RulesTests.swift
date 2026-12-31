@testable import DamasRules
import SuiteCore
import SuiteTestSupport
import Testing

private func targets(_ position: DamasPosition) -> Set<Int> { Set(position.legalMoves.map { $0.to + 1 }) }

/// O lance entre duas casas, na numeração oficial.
private func move(_ from: Int, _ to: Int, in state: DamasState) throws -> DamasMove {
    try #require(state.legalMoves.first { $0.from == from - 1 && $0.to == to - 1 }, "\(from)-\(to) não é legal")
}

private func play(_ state: DamasState, _ moves: [(Int, Int)]) throws -> DamasState {
    try moves.reduce(state) { try #require(DamasRules.applying(move($1.0, $1.1, in: $0), to: $0)) }
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<40 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            let presets: [DamasRuleSet] = [.brazilian, .international, .russian, .american, .giveaway]
            let rules = seed < 20 ? presets[Int(seed) % 5] : randomRules(&random)
            try checkRules(
                DamasRules.self, options: .init(rules: rules, opponent: .person), seed: seed, maxMoves: 150,
                choose: { state, random in random.element(of: state.legalMoves) },
                invariant: { state in
                    let p = state.position
                    #expect(p.white & p.black == 0 && p.kings & ~(p.white | p.black) == 0)
                    #expect(p.white & ~p.kings & p.geometry.topRow == 0)
                    #expect(p.black & ~p.kings & p.geometry.bottomRow == 0)
                })
        }
    }

    @Test func startingPosition() throws {
        let state = try DamasRules.newGame(options: .init(), seed: 1)
        #expect(state.position.notation == "W:W21,22,23,24,25,26,27,28,29,30,31,32:B1,2,3,4,5,6,7,8,9,10,11,12")
        #expect(state.legalMoves.count == 7)
        // A casa escura de canto fica embaixo à esquerda.
        #expect(state.position.geometry.square(at: GridPoint(7, 0)) == 28)
        #expect(DamasPosition(rules: .american).sideToMove == .black)
        #expect(DamasPosition(rules: .international).count(of: .white) == 20)
    }

    @Test func majorityIsARule() throws {
        // A pedra em 23 pode levar uma peça por um lado ou duas pelo outro.
        let text = "W:W23:B19,18,9"
        let brazilian = try position(text)
        #expect(brazilian.legalMoves.map(\.captureCount) == [2])
        var free = DamasRuleSet.brazilian
        free.majorityCapture = false
        #expect(Set(try position(text, free).legalMoves.map(\.captureCount)) == [1, 2])
    }

    @Test func captureIsMandatoryUnlessTurnedOff() throws {
        let text = "W:W22,32:B18"
        #expect(try position(text).legalMoves.allSatisfy(\.isCapture))
        var free = DamasRuleSet.brazilian
        free.mandatoryCapture = false
        let moves = try position(text, free).legalMoves
        #expect(moves.contains { $0.isCapture } && moves.contains { !$0.isCapture })
    }

    @Test func menCaptureBackwardIsARule() throws {
        let text = "W:W14:B18"
        #expect(try position(text).legalMoves.map(\.isCapture) == [true])
        #expect(try position(text, .american).legalMoves.allSatisfy { !$0.isCapture })
    }

    @Test func kingsFlyOrWalk() throws {
        let text = "W:WK29:B1"
        #expect(try position(text).legalMoves.count == 7)
        #expect(try position(text, .american).legalMoves.count == 1)
    }

    @Test func passingTheLastRowCrownsOnlyInRussian() throws {
        // De 10, a pedra captura 6 e chega a 1, ou captura 7, passa pela fileira de cima e volta capturando 8.
        let text = "W:W10:B7,8"
        let brazilian = try #require(try position(text).legalMoves.first)
        #expect(brazilian.captureCount == 2 && !brazilian.promotes)
        #expect(try position(text, .russian).legalMoves.allSatisfy { $0.captureCount == 2 && $0.promotes })
    }

    @Test func capturedPiecesBlockUntilTheEnd() throws {
        // As contagens com damas em `MoveTests` dependem disto; aqui, nenhuma peça é saltada duas vezes.
        var random = SeededGenerator(seed: 5)
        for _ in 0..<2000 {
            let squares = random.shuffled(1...32)
            let text = "W:WK\(squares[0]):B" + squares[1...8].map { "K\($0)" }.joined(separator: ",")
            for move in try position(text).legalMoves where move.isCapture {
                for route in try position(text).routes(of: move) { #expect(route.count == move.captureCount) }
            }
        }
    }

    @Test func losesWhoCannotMove() throws {
        // A única pedra preta fica presa atrás de duas brancas.
        let state = DamasState(position: try position("W:W13,14,21:B5"))
        let next = try play(state, [(14, 9)])
        #expect(next.ending == nil)
        let blocked = DamasState(position: try position("B:W9,14:B5"))
        #expect(blocked.ending == .noMoves(winner: .white))
        #expect(DamasRules.status(of: blocked) == .finished(.won(by: [Seat(0)])))
        #expect(DamasState(position: try position("B:W9:B")).ending == .noMoves(winner: .white))
    }

    /// As mesmas posições de cima, com o vencedor trocado.
    @Test func theGiveawayInvertsTheWinner() throws {
        #expect(DamasState(position: try position("B:W9,14:B5", .giveaway)).ending == .noMoves(winner: .black))
        #expect(DamasState(position: try position("B:W9:B", .giveaway)).ending == .noMoves(winner: .black))
        var rules = DamasRuleSet.giveaway
        rules.mandatoryCapture = false
        #expect(throws: DamasRules.InvalidOptions.self) { try DamasRules.newGame(options: .init(rules: rules), seed: 1) }
    }

    @Test func threefoldRepetitionDraws() throws {
        var state = DamasState(position: try position("W:WK29,K30,21:BK4,K3,5"))
        let cycle = [(30, 26), (3, 7), (26, 30), (7, 3)]
        state = try play(state, cycle)
        #expect(state.ending == nil)
        state = try play(state, Array(cycle.dropLast()))
        #expect(state.ending == nil)
        state = try play(state, [(7, 3)])
        #expect(state.ending == .repetition)
        #expect(DamasRules.status(of: state) == .finished(.draw))
        #expect(state.legalMoves.isEmpty)
    }

    @Test func shortEndgamesDrawAfterFiveMovesEach() throws {
        let text = "W:WK29,K32:BK3"
        func plies(_ rules: DamasRuleSet) throws -> (Int, DamasState.Ending?) {
            var state = DamasState(position: try position(text, rules))
            var random = SeededGenerator(seed: 3)
            var count = 0
            while state.ending == nil {
                // Nunca oferece captura, para o material não mudar, nem deixa a posição se repetir.
                let quiet = state.legalMoves.filter { move in
                    let next = state.position.applying(move)
                    return !move.isCapture && !next.legalMoves.contains(where: \.isCapture)
                        && !state.previousKeys.contains(next.key)
                }
                guard let move = random.element(of: quiet) else { break }
                state = try #require(DamasRules.applying(move, to: state))
                count += 1
            }
            return (count, state.ending)
        }
        let short = try plies(.brazilian)
        #expect(short.0 == 10 && short.1 == .endgame)
        var long = DamasRuleSet.brazilian
        long.shortEndgames = false
        let other = try plies(long)
        #expect(other.0 > 10 && other.1 != .endgame)
    }

    @Test func endgameKinds() throws {
        #expect(try position("W:WK29,K32:BK3,K4").endgame == .short)
        #expect(try position("W:WK29:BK3,7").endgame == .short)
        #expect(try position("W:WK29,25:BK3,7").endgame == nil)
        #expect(try position("W:WK29,K30,K31:BK3").endgame == nil)
        #expect(try position("W:WK46,K47,33:BK3", .international).endgame == .loneKing)
        #expect(try position("W:WK46,K47,33:B3", .international).endgame == nil)
    }

    @Test func kingMovesAloneDraw() throws {
        #expect(try play(DamasState(position: try position("W:WK29,21:BK4,5")), [(29, 25)]).position.kingPlies == 1)
        #expect(try play(DamasState(position: try position("W:WK29,21:BK4,5")), [(21, 17)]).position.kingPlies == 0)
    }

    @Test func rejectsImpossibleOptions() {
        var rules = DamasRuleSet.brazilian
        rules.side = 9
        #expect(throws: DamasRules.InvalidOptions.self) { try DamasRules.newGame(options: .init(rules: rules), seed: 1) }
    }
}
