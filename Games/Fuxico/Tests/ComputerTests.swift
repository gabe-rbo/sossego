@testable import FuxicoRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// Cada nível vence o anterior, trocando de lugar com os mesmos cestos.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let games = stronger == .mestre ? 8 : stronger == .casual ? 200 : 40
        var wins = 0.0
        for game in 0..<games {
            let strong = game % 2
            var random = SeededGenerator(seed: UInt64(game))
            var state = try FuxicoRules.newGame(options: .init(), seed: UInt64(game / 2))
            while let seat = FuxicoRules.seatToMove(in: state) {
                let computer = FuxicoComputer(level: seat.index == strong ? stronger : weaker)
                let move = try computer.chooseMove(
                    from: FuxicoRules.observation(of: state, for: seat), seat: seat, random: &random)
                state = try #require(FuxicoRules.applying(move, to: state), "\(move) não é legal")
            }
            let winners = state.winners!
            wins += winners.count == 2 ? 0.5 : winners == [strong] ? 1 : 0
        }
        print("torneio: \(stronger.name) fez \(wins) de \(games) contra \(weaker.name)")
        #expect(wins * 2 > Double(games))
    }

    @Test(arguments: [3, 4])
    func biggerTablesFinish(_ players: Int) throws {
        for goal in 1...2 {
            var random = SeededGenerator(seed: 2)
            var state = try FuxicoRules.newGame(options: .init(players: players, goal: goal), seed: 6)
            while let seat = FuxicoRules.seatToMove(in: state) {
                let level = ComputerLevel.allCases[seat.index]
                var twin = random
                let move = try FuxicoComputer(level: level).chooseMove(from: state.table, seat: seat, random: &random)
                #expect(try FuxicoComputer(level: level).chooseMove(from: state.table, seat: seat, random: &twin) == move)
                state = try #require(FuxicoRules.applying(move, to: state))
            }
            #expect(state.winners?.isEmpty == false && state.table.round <= FuxicoTable.lastRound)
        }
    }
}
