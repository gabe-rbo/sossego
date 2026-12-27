@testable import BatalhaNavalRules
import SuiteCore
import Testing

/// Tiros que o nível gasta para afundar a frota sorteada com esta semente.
private func shotsToWin(_ level: ComputerLevel, _ options: BatalhaNavalOptions, seed: UInt64) throws -> Int {
    var random = SeededGenerator(seed: seed + 99)
    let fleet = try BatalhaNavalRules.newGame(options: options, seed: seed).seas[1].ships
    var state = BatalhaNavalState(options: options, person: fleet, computer: fleet)
    let corners = BatalhaNavalRules.size.points
    while state.winner == nil {
        let move: BatalhaNavalRules.Move
        if state.turn == BatalhaNavalRules.person {
            move = try BatalhaNavalComputer(level: level).chooseMove(
                from: BatalhaNavalRules.observation(of: state, for: state.turn), seat: state.turn, random: &random)
        } else {
            // O outro lado atira em ordem e, sem querer, pode ganhar antes: aí a conta para.
            move = .fire(corners.first(where: state.canFire)!)
        }
        state = try #require(BatalhaNavalRules.applying(move, to: state))
    }
    return state.seas[1].shots.count
}

@Suite struct ComputerTests {
    static let options = [
        BatalhaNavalOptions(), BatalhaNavalOptions(fleet: .ten, allowsTouching: true, announcesSunk: false),
    ]

    /// Trocar a frota escondida sem mudar os tiros à vista não muda a mira.
    @Test(arguments: ComputerLevel.allCases)
    func neverSeesTheFleet(_ level: ComputerLevel) throws {
        let here = [Ship(bow: GridPoint(0, 0), length: 3, isHorizontal: true), Ship(bow: GridPoint(9, 0), length: 2, isHorizontal: true)]
        let there = [Ship(bow: GridPoint(0, 0), length: 3, isHorizontal: false), Ship(bow: GridPoint(4, 6), length: 2, isHorizontal: false)]
        let moves = try [here, there].map { fleet in
            var state = BatalhaNavalState(options: .init(shots: .three), person: here, computer: fleet)
            for point in [GridPoint(0, 0), GridPoint(7, 7)] {
                state = try #require(BatalhaNavalRules.applying(.fire(point), to: state))
            }
            var random = SeededGenerator(seed: 3)
            return try BatalhaNavalComputer(level: level).chooseMove(
                from: BatalhaNavalRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
        }
        #expect(moves[0] == moves[1])
    }

    /// Com poucas frotas possíveis, a conta do Mestre bate com a contagem de todas elas.
    @Test func imaginedFleetsMatchTheCount() throws {
        let options = BatalhaNavalOptions()
        // Só a linha de cima continua aberta, com um acerto na terceira casa; faltam um navio de 3 e dois de 2.
        var marks = Array(repeating: SeaMark.miss, count: 100)
        for column in 0..<10 { marks[column] = .unknown }
        marks[2] = .hit
        let lengths = [3, 2, 2]
        let chart = Chart(BatalhaNavalObservation(options: options, marks: marks, afloat: lengths))
        var counts = [Double](repeating: 0, count: 100), fleets = 0.0
        for a in chart.berths[0] {
            for b in chart.berths[1] where !b.cells.meets(a.reach) {
                for c in chart.berths[2] where !c.cells.meets(a.reach | b.reach) {
                    let all = a.cells | b.cells | c.cells
                    guard chart.hits.subtracting(all).isEmpty else { continue }
                    fleets += 1
                    for index in all.indices { counts[index] += 1 }
                }
            }
        }
        var random = SeededGenerator(seed: 1)
        let guess = try #require(try chart.imaginedFleets(20_000, &random))
        #expect(fleets > 4)
        for column in 0..<10 {
            #expect(abs(guess[column] / guess[2] - counts[column] / fleets) < 0.02, "coluna \(column)")
        }
    }

    /// Cada nível precisa de menos tiros que o anterior, nas mesmas frotas.
    @Test(arguments: options)
    func eachLevelNeedsFewerShots(_ options: BatalhaNavalOptions) throws {
        let averages = try ComputerLevel.allCases.map { level in
            let fleets = level == .mestre ? 40 : 150
            let total = try (0..<fleets).reduce(0) { try $0 + shotsToWin(level, options, seed: UInt64($1)) }
            return Double(total) / Double(fleets)
        }
        print("tiros até vencer: \(averages)")
        for (stronger, weaker) in zip(averages.dropFirst(), averages) { #expect(stronger < weaker) }
    }
}
