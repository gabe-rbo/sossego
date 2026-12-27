@testable import CanteiroRules
import SuiteCore
import Testing

@Suite struct ComputerTests {
    /// Cada nível faz mais pontos que o anterior no um contra um, trocando quem começa.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let games = stronger == .mestre ? 8 : stronger == .forte ? 16 : 60
        var wins = 0.0
        for game in 0..<games {
            let strong = game % 2
            var random = SeededGenerator(seed: UInt64(game / 2 + 1))
            var state = try CanteiroRules.newGame(options: .init(table: .small, opponent: .person), seed: 1)
            while let seat = CanteiroRules.seatToMove(in: state) {
                let computer = CanteiroComputer(level: seat.index == strong ? stronger : weaker)
                let move = try computer.chooseMove(from: state, seat: seat, random: &random)
                state = try #require(CanteiroRules.applying(move, to: state), "\(move) não é legal")
            }
            let winners = state.winners!
            wins += winners.count == 2 ? 0.5 : winners == [strong] ? 1 : 0
        }
        print("torneio: \(stronger.name) fez \(wins) de \(games) contra \(weaker.name)")
        #expect(wins * 2 > Double(games))
    }

    /// Os quatro jeitos de jogar chegam ao fim com qualquer nível, e a mesma semente repete a jogada.
    @Test(arguments: CanteiroRules.Table.allCases)
    func everyTableFinishes(_ table: CanteiroRules.Table) throws {
        var random = SeededGenerator(seed: 3)
        var state = try CanteiroRules.newGame(options: .init(table: table, opponent: .person), seed: 1)
        while let seat = CanteiroRules.seatToMove(in: state) {
            let level: ComputerLevel = state.planted.count % 20 == 7 ? .forte : [.iniciante, .casual, .intermediario][seat.index % 3]
            var twin = random
            let move = try CanteiroComputer(level: level).chooseMove(from: state, seat: seat, random: &random)
            #expect(try CanteiroComputer(level: level).chooseMove(from: state, seat: seat, random: &twin) == move)
            state = try #require(CanteiroRules.applying(move, to: state))
        }
        #expect(state.isOver && state.winners?.isEmpty == false)
    }
}
