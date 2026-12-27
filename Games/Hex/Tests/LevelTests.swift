@testable import HexRules
import SuiteCore
import Testing

/// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
@Suite struct LevelTests {
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        // Forte e Mestre jogam com um quinto do esforço de verdade, os dois na mesma proporção.
        let isSlow = stronger == .mestre
        let pairs = stronger <= .intermediario ? 20 : 12
        func player(_ level: ComputerLevel) -> HexComputer {
            var computer = HexComputer(level: level, timeLimit: nil)
            if isSlow { computer.skill.playouts /= 5 }
            return computer
        }
        let (strong, weak) = (player(stronger), player(weaker))
        var wins = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 1)
            let opening = GridPoint(random.int(below: 9), random.int(below: 9))
            if try winner(red: strong, blue: weak, opening: opening, random: &random) == .red { wins += 1 }
            if try winner(red: weak, blue: strong, opening: opening, random: &random) == .blue { wins += 1 }
        }
        print("torneio: \(stronger.name) \(wins) de \(pairs * 2) contra \(weaker.name)")
        #expect(wins * 100 >= pairs * 2 * 65)
    }

    private func winner(
        red: HexComputer, blue: HexComputer, opening: GridPoint, random: inout SeededGenerator
    ) throws -> HexColor? {
        var state = try played(opening.hexName, side: 9, allowsSwap: false)
        while let seat = HexRules.seatToMove(in: state) {
            let move = try (seat.index == 0 ? red : blue).chooseMove(
                from: HexRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(HexRules.applying(move, to: state))
        }
        return state.winner
    }
}
