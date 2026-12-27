@testable import GamaoRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// O computador decide igual quando só muda o que ele não pode ver.
    @Test func neverSeesTheNextRoll() throws {
        let board = GamaoBoard.start
        let a = GamaoState(board: board, turn: .dark, dice: [6, 1], seed: 1)
        let b = GamaoState(board: board, turn: .dark, dice: [6, 1], seed: 2)
        #expect(a != b)
        let seat = GamaoPlayer.dark.seat
        #expect(GamaoRules.observation(of: a, for: seat) == GamaoRules.observation(of: b, for: seat))
    }

    /// Aberturas em que os jogadores fortes concordam.
    @Test(arguments: [ComputerLevel.forte, .mestre], [
        ([3, 1], [8, 6]), ([4, 2], [8, 6]), ([6, 1], [13, 8]),
    ])
    func makesTheKnownOpeningPoints(_ level: ComputerLevel, _ opening: (dice: [Int], from: [Int])) throws {
        var state = GamaoState(board: .start, turn: .light, dice: opening.dice)
        var random = SeededGenerator(seed: 1)
        while !state.legalSteps.isEmpty {
            let move = try GamaoComputer(level: level).chooseMove(
                from: GamaoRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
            state = try #require(GamaoRules.applying(move, to: state))
        }
        #expect(state.trace.map(\.step.from).sorted() == opening.from.sorted())
    }

    @Test func cubeDecisionsMakeSense() throws {
        let scoring = GamaoRules.Scoring(target: 7, usesCube: true)
        var random = SeededGenerator(seed: 1)
        func choose(_ state: GamaoState, _ seat: Int) throws -> GamaoRules.Move {
            try GamaoComputer(level: .mestre).chooseMove(
                from: GamaoRules.observation(of: state, for: Seat(seat)), seat: Seat(seat), random: &random)
        }
        let start = GamaoState(board: .start, turn: .light, dice: [], scoring: scoring)
        #expect(try choose(start, 0) == .roll)
        #expect(try choose(#require(GamaoRules.applying(.double, to: start)), 1) == .accept)
        // Corrida quase ganha: dobra, e o outro lado desiste.
        let race = try #require(GamaoBoard(light: [1: 2, 2: 2, 3: 1], dark: [6: 6, 5: 5, 4: 3]))
        let ahead = GamaoState(board: race, turn: .light, dice: [], scoring: scoring)
        #expect(try choose(ahead, 0) == .double)
        #expect(try choose(#require(GamaoRules.applying(.double, to: ahead)), 1) == .decline)
    }

    /// Cada nível faz mais pontos que o anterior, com os mesmos dados dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 100 : 150
        let players = [GamaoComputer(level: stronger), GamaoComputer(level: weaker)]
        var points = 0
        for pair in 0..<pairs {
            for strongSeat in 0..<2 {
                var random = SeededGenerator(seed: UInt64(pair) &* 31 &+ 7)
                var state = try GamaoRules.newGame(
                    options: .init(scoring: .init(target: 3), opponent: .person), seed: UInt64(pair))
                // Um jogo só: conta quem fez os pontos dele.
                while state.lastEnd == nil, let seat = GamaoRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: GamaoRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(GamaoRules.applying(move, to: state))
                }
                let end = try #require(state.lastEnd)
                points += end.winner.seat.index == strongSeat ? end.points : -end.points
            }
        }
        print("torneio: \(stronger.name) fez \(points) pontos a mais que \(weaker.name) em \(pairs * 2) jogos")
        #expect(points > 0)
    }
}
