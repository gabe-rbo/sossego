import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import BlackjackRules

enum Arena {
    /// Quantas partidas de quatro lugares `strong` ganha contra três `weak`, menos o quarto que a sorte daria. O mesmo
    /// sapato é jogado quatro vezes, com o forte em cada lugar.
    static func advantage(
        _ strong: BlackjackComputer, _ weak: BlackjackComputer, options: Options = .standard, shoes: Int
    ) async throws -> (rate: Double, error: Double) {
        let lanes = 3, players = options.players
        let results = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: shoes, by: lanes).map { seed in
                        var total = 0.0
                        for place in 0..<players {
                            let end = try play(options: options, seed: UInt64(seed)) { $0 == place ? strong : weak }
                            if end.leaders.contains(place) { total += 1 / Double(end.leaders.count) }
                        }
                        return (total - 1) / Double(players)
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let mean = results.reduce(0, +) / Double(results.count)
        let variance = results.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(results.count - 1)
        return (mean, (variance / Double(results.count)).squareRoot())
    }

    /// Uma partida inteira. Ninguém é "o jogador": ela segue enquanto houver dois com fichas.
    @discardableResult static func play(
        options: Options, seed: UInt64, player: (Int) -> BlackjackComputer, each: (State) throws -> Void = { _ in }
    ) throws -> State {
        var state = try BlackjackRules.newGame(options: options, seed: seed)
        state.people = Array(0..<options.players)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = BlackjackRules.seatToMove(in: state) {
            try each(state)
            let move = try player(seat.index).chooseMove(
                from: BlackjackRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.after(move), "jogada ilegal: \(move)")
        }
        return state
    }
}

/// Em série: cada comparação já usa vários núcleos.
@Suite(.serialized) struct ComputerTests {
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        let result = try await Arena.advantage(
            Self.quick(strong, simulations: 500), Self.quick(weak, simulations: 500), shoes: strong == .mestre ? 120 : 600)
        print("ESCALA \(strong) x \(weak): \(result.rate) ± \(result.error)")
        #expect(result.rate > 2 * result.error, "\(strong) x \(weak): \(result.rate) ± \(result.error)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            #expect(try Arena.play(options: options, seed: UInt64(index)) { _ in Self.quick(level, simulations: 60) }.isMatchOver)
        }
    }

    /// O mesmo nível com menos simulações do que no app: mais rápido, e nunca mais forte.
    static func quick(_ level: ComputerLevel, simulations: Int) -> BlackjackComputer {
        var skill = BlackjackSkill.of(level)
        skill.simulations = min(skill.simulations, simulations)
        return BlackjackComputer(skill: skill)
    }

    /// As decisões conhecidas da estratégia básica, com seis baralhos e a banca parando em 17.
    @Test func playsBasicStrategy() {
        let odds = BlackjackOdds(options: .standard, unseen: [Card].decks(6))
        func choice(_ hand: String, _ up: Int, surrender: Bool = false) -> BlackjackOdds.Action {
            let cards = cards(hand)
            var table = BlackjackOdds.Table(odds, up: up)
            return table.choose(HandValue(cards), pair: cards[0].points == cards[1].points ? cards[0].points : nil,
                                canDouble: true, canSurrender: surrender).action
        }
        #expect(choice("10 6", 10) == .hit && choice("10 6", 10, surrender: true) == .surrender && choice("10 6", 6) == .stand)
        #expect(choice("10 2", 4) == .stand && choice("10 2", 2) == .hit && choice("10 7", 1) == .stand)
        #expect(choice("5 6", 6) == .double && choice("5 5", 5) == .double && choice("6 3", 7) == .hit && choice("6 3", 3) == .double)
        #expect(choice("8 8", 6) == .split && choice("A A", 10) == .split && choice("K K", 6) == .stand)
        #expect(choice("9 9", 7) == .stand && choice("9 9", 9) == .split && choice("4 4", 10) == .hit)
        #expect(choice("A 7", 9) == .hit && choice("A 7", 2) == .stand && choice("A 7", 4) == .double && choice("A 6", 10) == .hit)
    }

    /// A vantagem calculada é a que se conhece para estas regras, e a que as regras do jogo dão de verdade.
    @Test func theEdgeIsRight() throws {
        let options = Options(players: 1, rounds: 1)
        let odds = BlackjackOdds(options: options, unseen: [Card].decks(6)), edge = odds.edge()
        var random = SeededGenerator(seed: 1), total = 0.0, squares = 0.0
        let count = 60_000
        for _ in 0..<count {
            var state = try BlackjackRules.newGame(options: options, seed: random.next())
            state.bet(100)
            while state.phase != .over {
                if state.phase == .insurance { state.insure(false); continue }
                let hand = state.hand!
                var table = BlackjackOdds.Table(odds, up: state.dealer[0].points)
                switch table.choose(hand.value, pair: BlackjackRules.canSplit(in: state) ? hand.cards[0].points : nil,
                                    canDouble: BlackjackRules.canDouble(in: state), canSurrender: BlackjackRules.canSurrender(in: state)).action {
                case .stand: state.stand()
                case .hit: state.hit()
                case .double: state.double()
                case .split: state.split()
                case .surrender: state.surrender()
                }
            }
            let net = Double(state.players[0].net) / 100
            total += net
            squares += net * net
        }
        let mean = total / Double(count), error = (squares / Double(count) / Double(count)).squareRoot()
        print("VANTAGEM calculada \(edge), jogada \(mean) ± \(error)")
        #expect((-0.007 ... 0.001).contains(edge) && abs(mean - edge) < 4 * error)
    }

    /// Trocar a carta fechada e a ordem do sapato não muda a decisão.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 99)
        var changed = 0
        for seed in 0..<2 as Range<UInt64> {
            try Arena.play(options: Options(rounds: 10), seed: seed, player: { _ in BlackjackComputer(level: .casual) }) { state in
                let seat = BlackjackRules.seatToMove(in: state)!
                let seen = BlackjackRules.observation(of: state, for: seat), other = state.reimagined(&random)
                #expect(BlackjackRules.observation(of: other, for: seat) == seen)
                var first = SeededGenerator(seed: 3), second = first
                let computer = BlackjackComputer(level: level)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                #expect(try real == computer.chooseMove(
                    from: BlackjackRules.observation(of: other, for: seat), seat: seat, random: &second))
                if other.dealer != state.dealer { changed += 1 }
            }
        }
        #expect(changed > 20, "\(changed)")
    }

    @Test func theMasterIsQuick() throws {
        var slowest = Duration.zero
        for seed in 0..<3 as Range<UInt64> {
            try Arena.play(options: Options(players: 5, rounds: 10), seed: seed, player: { _ in BlackjackComputer(level: .forte) }) { state in
                let seat = BlackjackRules.seatToMove(in: state)!
                var random = SeededGenerator(seed: 1)
                let time = try ContinuousClock().measure {
                    _ = try BlackjackComputer(level: .mestre).chooseMove(
                        from: BlackjackRules.observation(of: state, for: seat), seat: seat, random: &random)
                }
                slowest = max(slowest, time)
            }
        }
        print("TEMPO \(slowest)")
        #expect(slowest < .seconds(3))
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try BlackjackRules.newGame(options: .standard, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            let seat = BlackjackRules.seatToMove(in: state)!
            return try BlackjackComputer(level: .mestre).chooseMove(
                from: BlackjackRules.observation(of: state, for: seat), seat: seat, random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
