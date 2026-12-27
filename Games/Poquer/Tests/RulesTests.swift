import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import PoquerRules

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<12 as Range<UInt64> {
            try checkRules(PoquerRules.self, options: options, seed: seed, maxMoves: 1500, choose: { state, random in
                someMove(state, &random)
            }, invariant: { state in
                #expect(state.isWhole)
                #expect(state.players.reduce(state.pot) { $0 + $1.chips } == options.players * options.stack)
                #expect(state.players.allSatisfy { $0.chips >= 0 && $0.chips % 5 == 0 })
                let moves = PoquerRules.legalMoves(in: state)
                #expect(moves.isEmpty == state.isMatchOver && moves.prefix(3).allSatisfy { PoquerRules.applying($0, to: state) != nil })
                if state.isOver {
                    #expect(state.awards.reduce(0) { $0 + $1.amount } == state.players.reduce(0) { $0 + $1.won })
                } else {
                    #expect(state.players[state.turn].canAct && state.pots.reduce(0) { $0 + $1.amount } == state.pot)
                }
            })
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try PoquerRules.newGame(options: Options(players: 2), seed: 2026)
        #expect("\(state.players[0].cards) \(state.deck.suffix(5)) \(state.button)" == "[2♦, 6♠] [J♣, 7♠, K♥, 10♠, Q♥] 1")
    }

    @Test func blindsAndOrder() throws {
        let four = try State.table(chips: [1000, 1000, 1000, 1000])
        #expect(four.players.map(\.bet) == [0, 10, 20, 0] && four.turn == 3 && four.button == 0 && four.cost == 20)
        let flop = try #require(four.after(.call, .call, .call, .check))
        #expect(flop.street == .flop && flop.board.count == 3 && flop.turn == 1 && flop.pot == 80)
        // Entre dois, o botão põe o small, fala primeiro antes do flop e por último depois.
        let two = try State.table(chips: [1000, 1000])
        #expect(two.players.map(\.bet) == [10, 20] && two.turn == 0)
        #expect(try #require(two.after(.call, .check)).turn == 1)
    }

    /// O big blind ainda pode aumentar se todos só pagaram.
    @Test func theBigBlindHasAnOption() throws {
        let state = try #require(try State.table(chips: [1000, 1000, 1000]).after(.call, .call))
        #expect(state.street == .preflop && state.turn == 2 && PoquerRules.raiseRange(in: state) == 40...1000)
        #expect(state.after(.raise(to: 60))?.turn == 0)
    }

    @Test func raises() throws {
        let state = try State.table(chips: [1000, 1000, 1000])
        #expect(PoquerRules.raiseRange(in: state) == 40...1000 && state.after(.raise(to: 35)) == nil && state.after(.raise(to: 42)) == nil)
        #expect(state.after(.check) == nil)
        // Aumento de 80: o próximo vai a 180, no mínimo.
        let next = try #require(state.after(.raise(to: 100)))
        #expect(PoquerRules.raiseRange(in: next) == 180...1000)
        // Depois do flop, a menor aposta é um big blind, e não se desiste de graça.
        let flop = try #require(state.after(.call, .call, .check))
        #expect(PoquerRules.raiseRange(in: flop) == 20...980 && flop.after(.fold) == nil && flop.after(.call) == nil)
    }

    /// Um all-in menor que um aumento inteiro não devolve a palavra a quem já jogou; dois que somam um inteiro, sim.
    @Test func shortAllIns() throws {
        let short = try #require(try State.table(chips: [1000, 150, 1000]).after(.raise(to: 100), .raise(to: 150)))
        #expect(PoquerRules.raiseRange(in: short) == 230...1000)
        let back = try #require(short.after(.call))
        #expect(back.turn == 0 && back.cost == 50 && PoquerRules.raiseRange(in: back) == nil)
        // Fala primeiro o lugar 3, que aumenta para 100. Um all-in de 150 não basta; outro até 200 completa um aumento.
        let one = try #require(try State.table(chips: [150, 1000, 1000, 1000]).after(.raise(to: 100), .raise(to: 150), .call, .call))
        #expect(one.turn == 3 && one.cost == 50 && PoquerRules.raiseRange(in: one) == nil)
        let two = try #require(try State.table(chips: [150, 200, 1000, 1000])
            .after(.raise(to: 100), .raise(to: 150), .raise(to: 200), .call))
        #expect(two.turn == 3 && two.cost == 100 && PoquerRules.raiseRange(in: two) == 280...1000)
    }

    @Test func potLimit() throws {
        let state = try State.table(chips: [1000, 1000, 1000], options: Options(limit: .pot))
        // Paga 20, o pote vai a 50, e aumenta 50.
        #expect(PoquerRules.raiseRange(in: state) == 40...70)
        let flop = try #require(state.after(.call, .call, .check))
        #expect(PoquerRules.raiseRange(in: flop) == 20...60)
    }

    @Test func fixedLimit() throws {
        let state = try State.table(chips: [1000, 1000, 1000], options: Options(limit: .fixed))
        #expect(PoquerRules.raiseRange(in: state) == 40...40)
        let capped = try #require(state.after(.raise(to: 40), .raise(to: 60), .raise(to: 80)))
        #expect(PoquerRules.raiseRange(in: capped) == nil)
        let turn = try #require(state.after(.call, .call, .check, .check, .check, .check))
        #expect(turn.street == .turn && PoquerRules.raiseRange(in: turn) == 40...40)
        let two = try #require(try State.table(chips: [1000, 1000], options: Options(limit: .fixed))
            .after(.raise(to: 40), .raise(to: 60), .raise(to: 80), .raise(to: 100)))
        #expect(PoquerRules.raiseRange(in: two) == 120...120)
    }

    /// Se todos desistem, ninguém mostra, e o que não foi pago volta antes de contar o pote.
    @Test func everyoneFolds() throws {
        let end = try #require(try State.table(chips: [1000, 1000, 1000]).after(.raise(to: 200), .fold, .fold))
        #expect(end.isOver && end.players.map(\.chips) == [1030, 990, 980] && end.awards == [.init(amount: 50, winners: [0])])
        #expect(end.players.allSatisfy { !$0.isShown } && end.board.isEmpty)
        #expect(PoquerRules.observation(of: end, for: Seat(1)).players[0].cards.isEmpty)
    }

    @Test func sidePots() throws {
        let state = try State.table(chips: [100, 300, 1000], hands: ["A♠ A♥", "K♠ K♥", "Q♠ Q♥"], board: "2♣ 7♦ 9♣ 3♥ 4♦")
        let end = try #require(state.after(.raise(to: 100), .raise(to: 300), .call))
        #expect(end.isOver && end.board.count == 5 && end.players.allSatisfy(\.isShown))
        #expect(end.awards == [.init(amount: 300, winners: [0]), .init(amount: 400, winners: [1])])
        #expect(end.players.map(\.chips) == [300, 400, 700])
        // Quem cobre os outros recebe de volta o que ninguém pagou.
        let rich = try #require(try State.table(chips: [1000, 100], hands: ["Q♠ Q♥", "K♠ K♥"], board: "2♣ 7♦ 9♣ 3♥ 4♦")
            .after(.raise(to: 1000), .call))
        #expect(rich.players.map(\.chips) == [900, 200])
    }

    /// A ficha que sobra vai para quem está logo à esquerda do botão.
    @Test func splitPots() throws {
        let state = try State.table(chips: [1000, 1000, 1000], hands: ["A♠ 2♥", "3♠ 4♥", "A♥ 2♠"], board: "K♣ Q♦ 9♣ 8♥ 7♦")
        let river = try #require(state.after(.raise(to: 45), .fold, .call, .check, .check, .check, .check, .check))
        #expect(river.pot == 100 && river.after(.check)?.players.map(\.won) == [50, 0, 50])
        let small = try #require(try State.table(chips: [1000, 15, 1000], hands: ["A♠ 2♥", "3♠ 4♥", "A♥ 2♠"], board: "K♣ Q♦ 9♣ 8♥ 7♦")
            .after(.call, .call, .check, .check, .check, .check, .check, .check, .check))
        #expect(small.players.map(\.won) == [25, 0, 30])
    }

    /// Um big blind curto não barateia a mão para os outros.
    @Test func shortBlinds() throws {
        let state = try State.table(chips: [1000, 1000, 5])
        #expect(state.players[2].isAllIn && state.cost == 20)
        // O small já cobre os 5: se o outro sai, abrem-se as cartas e o resto volta.
        let end = try #require(state.after(.fold))
        #expect(end.isOver && end.board.count == 5 && end.players.reduce(0) { $0 + $1.won } == 10)
    }

    /// Com um só jogador ainda com fichas, a mesa se completa sozinha.
    @Test func allInRunsTheBoard() throws {
        let state = try #require(try State.table(chips: [1000, 200, 1000]).after(.fold, .raise(to: 200)))
        #expect(state.turn == 2 && !state.isOver && PoquerRules.raiseRange(in: state) == nil)
        #expect(state.after(.call)?.board.count == 5)
    }

    @Test func theButtonAndBlindsMove() throws {
        var state = try State.table(chips: [1000, 1000, 1000], options: Options(growth: 2))
        #expect(state.bigBlind == 20 && state.button == 0)
        state = try #require(state.after(.fold, .fold, .nextHand))
        #expect(state.button == 1 && state.bigBlind == 20 && state.turn == 1)
        state = try #require(state.after(.fold, .fold, .nextHand))
        #expect(state.bigBlind == 30 && state.players.map(\.bet).max() == 30)
        let options = Options(growth: 4, hasAnte: true)
        #expect(options.bigBlind(hand: 5) == 30 && options.ante(hand: 1) == 5 && options.ante(hand: 17) == 10)
        #expect(Options(growth: 0).bigBlind(hand: 500) == 20 && options.bigBlind(hand: 60) == 16_000)
        #expect((1...200).allSatisfy { options.bigBlind(hand: $0) % 10 == 0 && options.ante(hand: $0) % 5 == 0 })
        #expect(try State.table(chips: [1000, 1000, 1000], options: options).pot == 45)
    }

    @Test func whoRunsOutLeaves() throws {
        func end(people: [Int]?) throws -> State {
            var state = try State.table(chips: [100, 100, 1000], hands: ["5♠ J♥", "K♠ K♥", "Q♠ Q♥"], board: "2♣ 7♦ 9♣ 3♥ 4♦")
            state.people = people
            return try #require(state.after(.raise(to: 100), .call, .call))
        }
        let alone = try end(people: nil)
        #expect(alone.players.map(\.chips) == [0, 300, 900] && alone.isMatchOver)
        #expect(PoquerRules.status(of: alone) == .finished(.won(by: [Seat(2)])))
        let room = try end(people: [0, 1])
        #expect(!room.isMatchOver)
        let next = try #require(room.after(.nextHand))
        #expect(next.players[0].cards.isEmpty && next.players.map(\.bet) == [0, 10, 20] && next.turn == 1)
    }

    @Test func habitsAreCounted() throws {
        let state = try #require(try State.table(chips: [1000, 1000, 1000])
            .after(.raise(to: 60), .call, .fold, .check, .raise(to: 60), .fold))
        let habits = state.players.map(\.habits)
        #expect(habits.map(\.entered) == [1, 1, 0] && habits.map(\.raised) == [1, 0, 0] && habits.map(\.bets) == [1, 0, 0])
        #expect(habits.map(\.folds) == [0, 1, 0] && habits.map(\.faced) == [0, 1, 0])
    }

    @Test func presetsKeepWhatIsNotARule() {
        for preset in Options.presets {
            let result = Options(level: .forte, players: 2).with(rulesOf: preset.options)
            #expect(result.level == .forte && result.players == 2)
        }
    }
}
