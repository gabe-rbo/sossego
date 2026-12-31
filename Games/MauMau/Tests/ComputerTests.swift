import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import MauMauRules

enum Arena {
    /// Quanto `strong` perde a menos por rodada do que os três `weak`, em pontos. A mesma distribuição é jogada quatro
    /// vezes, com o forte em cada lugar.
    static func advantage(
        _ strong: MauMauComputer, _ weak: MauMauComputer, options: Options = .standard, deals: Int
    ) async throws -> (points: Double, error: Double, wins: Double) {
        let lanes = 3, players = options.players
        let results = try await withThrowingTaskGroup(of: [(Double, Double)].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: deals, by: lanes).map { seed in
                        var (total, wins) = (0.0, 0.0)
                        for place in 0..<players {
                            let result = try play(options: options, seed: UInt64(seed)) { $0 == place ? strong : weak }.result!
                            let others = Double(result.costs.reduce(0, +) - result.costs[place]) / Double(players - 1)
                            total += others - Double(result.costs[place])
                            if result.winner == place { wins += 1 }
                        }
                        return (total / Double(players), wins / Double(players))
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let count = Double(results.count), mean = results.reduce(0) { $0 + $1.0 } / count
        let variance = results.reduce(0) { $0 + ($1.0 - mean) * ($1.0 - mean) } / (count - 1)
        return (mean, (variance / count).squareRoot(), results.reduce(0) { $0 + $1.1 } / count)
    }

    /// Joga uma rodada.
    @discardableResult static func play(
        options: Options, seed: UInt64, player: (Int) -> MauMauComputer, each: (State) throws -> Void = { _ in }
    ) throws -> State {
        var state = try MauMauRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        var count = 0
        while state.phase != .over {
            try each(state)
            let seat = MauMauRules.seatToMove(in: state)!
            let move = try player(seat.index).chooseMove(
                from: MauMauRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.after(move), "jogada ilegal: \(move)")
            count += 1
            try #require(count < 5000)
        }
        return state
    }
}

/// Em série: cada comparação já usa vários núcleos.
@Suite(.serialized) struct ComputerTests {
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        // O mestre joga aqui com menos simulações do que no app: é mais rápido, e só pode deixá-lo mais fraco.
        let deals = strong == .mestre ? 600 : 800
        let result = try await Arena.advantage(Self.quick(strong), Self.quick(weak), deals: deals)
        print("ESCALA \(strong) x \(weak): \(result.points) ± \(result.error), vence \(result.wins)")
        #expect(result.points > 2 * result.error, "\(strong) x \(weak): \(result.points) ± \(result.error)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            #expect(try Arena.play(options: options, seed: UInt64(index)) { _ in Self.quick(level, worlds: 20) }.phase == .over)
        }
    }

    /// Com os efeitos trocados, jogar melhor continua valendo a pena.
    @Test func theMasterPlaysTheHouseRules() async throws {
        let options = Options.presets.first { $0.name == "Alemão" }!.options
        let steps: [(ComputerLevel, ComputerLevel)] = [(.mestre, .forte), (.forte, .intermediario)]
        for (strong, weak) in steps {
            let deals = strong == .mestre ? 400 : 2400
            let result = try await Arena.advantage(Self.quick(strong), Self.quick(weak), options: options, deals: deals)
            print("ALEMÃO \(strong) x \(weak): \(result.points) ± \(result.error), vence \(result.wins)")
            #expect(result.points > 2 * result.error, "\(strong) x \(weak): \(result.points) ± \(result.error)")
        }
    }

    static func quick(_ level: ComputerLevel, worlds: Int = 200) -> MauMauComputer {
        var skill = MauMauSkill.of(level)
        skill.worlds = min(skill.worlds, worlds)
        return MauMauComputer(skill: skill)
    }

    /// Trocar tudo o que o lugar não vê não muda a decisão.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 99)
        var changed = 0
        for seed in 0..<3 as Range<UInt64> {
            try Arena.play(options: Options(jokers: true), seed: seed, player: { _ in MauMauComputer(level: .casual) }) { state in
                let seat = MauMauRules.seatToMove(in: state)!
                let seen = MauMauRules.observation(of: state, for: seat)
                let other = state.reimagined(for: seat.index, &random)
                #expect(MauMauRules.observation(of: other, for: seat) == seen)
                var first = SeededGenerator(seed: 3), second = first
                let computer = MauMauComputer(level: level)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                #expect(try real == computer.chooseMove(
                    from: MauMauRules.observation(of: other, for: seat), seat: seat, random: &second))
                if other.hands != state.hands { changed += 1 }
            }
        }
        #expect(changed > 30, "\(changed)")
    }

    /// As mãos imaginadas têm o tamanho certo e respeitam o que cada um mostrou não ter.
    @Test func imaginesOnlyPossibleHands() throws {
        var random = SeededGenerator(seed: 5)
        var checked = 0
        for seed in 0..<10 as Range<UInt64> {
            try Arena.play(options: .standard, seed: seed, player: { _ in MauMauComputer(level: .intermediario) }) { state in
                let world = MauMauWorld(MauMauRules.observation(of: state, for: Seat(state.turn)))
                let table = world.sample(remembering: true, random: &random)
                #expect(table.hands.map(\.count) == state.hands.map(\.count) && table.hands[state.turn] == state.hands[state.turn])
                #expect(Set(table.allCards) == Set(state.allCards) && table.allCards.count == state.allCards.count)
                for seat in 0..<4 where seat != state.turn {
                    guard let lack = state.lacks[seat] else { continue }
                    let open = table.hands[seat].count { $0.choosesSuit || $0.suit == lack.suit || $0.rank == lack.rank }
                    #expect(open <= lack.drawnSince)
                    checked += 1
                }
            }
        }
        #expect(checked > 50, "\(checked)")
    }

    /// Uma decisão do mestre cabe folgada na pausa entre as jogadas.
    @Test func theMasterIsQuick() throws {
        var slowest = Duration.zero
        for seed in 0..<2 as Range<UInt64> {
            try Arena.play(options: Options(players: 6), seed: seed, player: { _ in MauMauComputer(level: .casual) }) { state in
                let seat = Seat(state.turn)
                var random = SeededGenerator(seed: 1)
                let time = try ContinuousClock().measure {
                    _ = try MauMauComputer(level: .mestre).chooseMove(
                        from: MauMauRules.observation(of: state, for: seat), seat: seat, random: &random)
                }
                slowest = max(slowest, time)
            }
        }
        print("TEMPO \(slowest)")
        #expect(slowest < .seconds(3))
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try MauMauRules.newGame(options: .standard, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            let seat = MauMauRules.seatToMove(in: state)!
            return try MauMauComputer(level: .mestre).chooseMove(
                from: MauMauRules.observation(of: state, for: seat), seat: seat, random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
