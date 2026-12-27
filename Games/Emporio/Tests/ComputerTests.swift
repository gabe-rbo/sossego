@testable import EmporioRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// Cada nível vence o anterior, trocando de lugar com os mesmos montes.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let games = stronger == .mestre ? 8 : stronger == .forte ? 40 : 200
        var wins = 0.0
        for game in 0..<games {
            let strong = game % 2
            var random = SeededGenerator(seed: UInt64(game))
            var state = try EmporioRules.newGame(options: .init(), seed: UInt64(game / 2))
            while let seat = EmporioRules.seatToMove(in: state) {
                let computer = EmporioComputer(level: seat.index == strong ? stronger : weaker)
                let move = try computer.chooseMove(
                    from: EmporioRules.observation(of: state, for: seat), seat: seat, random: &random)
                state = try #require(EmporioRules.applying(move, to: state), "\(move) não é legal")
            }
            let winners = state.winners!
            wins += winners.count == 2 ? 0.5 : winners == [strong] ? 1 : 0
        }
        print("torneio: \(stronger.name) fez \(wins) de \(games) contra \(weaker.name)")
        #expect(wins * 2 > Double(games))
    }

    @Test(arguments: [3, 4])
    func biggerTablesFinish(_ players: Int) throws {
        for goal in EmporioRules.goals {
            var random = SeededGenerator(seed: 2)
            var state = try EmporioRules.newGame(options: .init(players: players, goal: goal), seed: 6)
            while let seat = EmporioRules.seatToMove(in: state) {
                let level = ComputerLevel.allCases[seat.index]
                var twin = random
                let move = try EmporioComputer(level: level).chooseMove(from: EmporioRules.observation(of: state, for: seat), seat: seat, random: &random)
                #expect(try EmporioComputer(level: level).chooseMove(from: EmporioRules.observation(of: state, for: seat), seat: seat, random: &twin) == move)
                state = try #require(EmporioRules.applying(move, to: state))
            }
            #expect(state.winners?.isEmpty == false && state.table.round <= EmporioTable.lastRound)
        }
    }
}
