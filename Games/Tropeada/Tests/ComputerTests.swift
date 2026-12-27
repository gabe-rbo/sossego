import PlayoutKit
@testable import TropeadaRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// Joga uma partida e diz quem venceu, conferindo cada jogada.
    private func play(_ levels: [ComputerLevel], options: TropeadaRules.Options, seed: UInt64) throws -> [Int] {
        let computers = levels.map { level in
            var computer = TropeadaComputer(level: level, hasTrailBonus: options.hasTrailBonus)
            // O Mestre inteiro foi medido fora daqui; menos da metade do esforço basta para conferir a ordem dos níveis.
            if level == .mestre { computer.skill = .search(playouts: 500, trees: 4) }
            computer.limit = .seconds(30)
            return computer
        }
        var random = SeededGenerator(seed: seed)
        var state = try TropeadaRules.newGame(options: options, seed: seed / UInt64(options.players))
        while let seat = TropeadaRules.seatToMove(in: state) {
            let move = try computers[seat.index].chooseMove(
                from: TropeadaRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(TropeadaRules.applying(move, to: state), "\(move) não é legal")
        }
        return state.winners!
    }

    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let games = stronger == .mestre ? 10 : stronger == .forte ? 40 : 200
        var wins = 0.0
        for game in 0..<games {
            let strong = game % 2
            let winners = try play(strong == 0 ? [stronger, weaker] : [weaker, stronger], options: .init(mules: 20), seed: UInt64(game))
            wins += winners.count == 2 ? 0.5 : winners == [strong] ? 1 : 0
        }
        print("torneio: \(stronger.name) fez \(wins) de \(games) contra \(weaker.name)")
        #expect(wins * 2 > Double(games))
    }

    @Test(arguments: [3, 4])
    func biggerTablesFinish(_ players: Int) throws {
        for mules in TropeadaRules.muleCounts {
            let options = TropeadaRules.Options(players: players, mules: mules, hasTrailBonus: mules == 30)
            #expect(try !play(Array(ComputerLevel.allCases.prefix(3)) + Array(repeating: .casual, count: players - 3), options: options, seed: 4).isEmpty)
        }
    }

    /// As cartas que a mesa viu alguém pegar aparecem na mão que o computador imagina.
    @Test func imaginesWhatItSaw() throws {
        var random = SeededGenerator(seed: 6)
        var state = try TropeadaRules.newGame(options: .init(), seed: 6), checked = 0
        while let seat = TropeadaRules.seatToMove(in: state) {
            let seen = TropeadaRules.observation(of: state, for: seat)
            var position = TropeadaPosition(table: seen, hasTrailBonus: true), dice = PlayoutDice(seed: random.next())
            position.imagine(&dice)
            let rival = 1 - seat.index
            #expect(position.table.players[rival].hand!.covers(seen.players[rival].shown))
            #expect(position.table.players[rival].hand!.total == seen.players[rival].handCount)
            #expect(position.table.players[rival].orders!.count == seen.players[rival].orderCount)
            if !seen.players[rival].shown.isEmpty { checked += 1 }
            let move = try TropeadaComputer(level: .casual).chooseMove(from: seen, seat: seat, random: &random)
            state = try #require(TropeadaRules.applying(move, to: state))
        }
        #expect(checked > 10)
    }
}
