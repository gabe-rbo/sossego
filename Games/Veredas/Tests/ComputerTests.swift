import SuiteCore
import Testing
@testable @_spi(Tuning) import VeredasRules

enum Arena {
    static func play(_ options: Options, seed: UInt64, _ levels: [ComputerLevel],
                     each: (State, VeredasMove) throws -> Void = { _, _ in }) throws -> [Int] {
        var state = try VeredasRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = VeredasRules.seatToMove(in: state) {
            let move = try VeredasComputer(level: levels[seat.index]).chooseMove(
                from: VeredasRules.observation(of: state, for: seat), seat: seat, random: &random)
            try each(state, move)
            state = try #require(VeredasRules.applying(move, to: state), "jogada ilegal: \(move)")
        }
        return state.table.scores
    }

    /// Diferença média de pontos. Cada saco de peças é jogado duas vezes, trocando os lugares.
    static func margin(_ a: ComputerLevel, _ b: ComputerLevel, _ options: Options, seeds: Int) async throws
        -> (mean: Double, error: Double) {
        let lanes = 4
        let margins = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: seeds, by: lanes).map { seed in
                        let first = try play(options, seed: UInt64(seed), [a, b])
                        let second = try play(options, seed: UInt64(seed), [b, a])
                        return Double(first[0] - first[1] + second[1] - second[0]) / 2
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let mean = margins.reduce(0, +) / Double(margins.count)
        let variance = margins.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(margins.count - 1)
        return (mean, (variance / Double(margins.count)).squareRoot())
    }
}

@Suite(.serialized) struct ComputerTests {
    @Test(arguments: Array(zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst())), [false, true])
    func eachLevelBeatsThePrevious(levels: (weak: ComputerLevel, strong: ComputerLevel), isComplete: Bool) async throws {
        let (weak, strong) = levels, isMaster = strong == .mestre
        var options = isComplete ? Options.complete : .classic
        // Curta, para a escala inteira caber no tempo dos testes com o Mac ocupado.
        if isMaster || isComplete { options.length = .short }
        let result = try await Arena.margin(strong, weak, options, seeds: isMaster ? 12 : 24)
        print("ESCALA \(isComplete ? "completa" : "clássica") \(strong) x \(weak): \(result.mean) ± \(result.error)")
        #expect(result.mean > 2 * result.error, "\(strong) x \(weak): \(result.mean) ± \(result.error)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        let levels = (0..<options.players).map { [ComputerLevel.casual, .forte, .iniciante, .intermediario][$0 % 4] }
        #expect(try Arena.play(options, seed: 9, levels).contains { $0 > 0 })
    }

    /// Embaralhar as peças que faltam não muda a decisão de nenhum nível.
    @Test(arguments: ComputerLevel.allCases, [
        Options(length: .short), Options(length: .short, hasRiver: true, hasHummingbird: true, hasExtraWoods: true),
    ])
    func doesNotPeek(level: ComputerLevel, options: Options) throws {
        var shuffler = SeededGenerator(seed: 4), checked = 0
        _ = try Arena.play(options, seed: 21, [.casual, .casual]) { state, _ in
            guard state.land.tiles.count % 6 == 0, state.remaining > 1 else { return }
            var other = state
            shuffler.shuffle(&other.bag)
            #expect(other.bag != state.bag)
            let seat = Seat(state.turn)
            let moves = try [state, other].map {
                var random = SeededGenerator(seed: 77)
                return try VeredasComputer(level: level).chooseMove(
                    from: VeredasRules.observation(of: $0, for: seat), seat: seat, random: &random)
            }
            #expect(moves[0] == moves[1])
            checked += 1
        }
        #expect(checked > 3)
    }
}
