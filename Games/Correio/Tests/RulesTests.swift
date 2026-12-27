import SuiteCore
import SuiteTestSupport
import Testing
@testable import CorreioRules

typealias State = CorreioRules.State
typealias Move = CorreioRules.Move
typealias Options = CorreioOptions

let everyVariant: [Options] = (2...4).flatMap { players in
    Options.Length.allCases.map { Options(players: players, length: $0) }
} + [Options(players: 2, opensThree: false), Options(players: 3, breaksTies: false)]

/// Uma rodada montada à mão, com o lugar 0 na vez. `deck` sai de trás para a frente.
func table(_ hands: [Guest], drawn: Guest, deck: [Guest] = [.gossip, .gossip, .gossip], aside: Guest = .neighbor,
           options: Options = Options(length: .long)) -> State {
    var options = options
    options.players = hands.count
    var state = try! CorreioRules.newGame(options: options, seed: 1)
    state.hands = hands.map { Int8($0.rawValue) }
    state.deck = deck.map { Int8($0.rawValue) }
    state.aside = Int8(aside.rawValue)
    state.drawn = Int8(drawn.rawValue)
    state.turn = 0
    state.protected = hands.map { _ in false }
    return state
}

extension State {
    func after(_ moves: Move..., sourceLocation: SourceLocation = #_sourceLocation) -> State {
        moves.reduce(self) { state, move in
            guard let next = CorreioRules.applying(move, to: state) else {
                Issue.record("ilegal: \(move)", sourceLocation: sourceLocation)
                return state
            }
            return next
        }
    }
    func refuses(_ move: Move) -> Bool { CorreioRules.applying(move, to: self) == nil }
}

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<8 as Range<UInt64> {
            try checkRules(CorreioRules.self, options: options, seed: seed, maxMoves: 400, choose: { state, random in
                random.element(of: CorreioRules.legalMoves(in: state))
            }, invariant: { state in
                // Nenhuma carta some nem aparece.
                var cards = state.deck + state.hands + state.open + state.discards.flatMap { $0 } + [state.aside, state.drawn]
                cards.removeAll { $0 == 0 }
                #expect(cards.sorted() == Guest.allCases.flatMap { Array(repeating: Int8($0.rawValue), count: $0.copies) })
                for eye in state.hands.indices {
                    for owner in state.hands.indices where state.known[eye * state.players + owner] != 0 {
                        #expect(state.known[eye * state.players + owner] == state.hands[owner])
                    }
                }
                if state.phase == .play {
                    for seat in state.hands.indices where state.isIn(seat) {
                        #expect(state.excluded[seat] & (1 << UInt16(state.hands[seat])) == 0, "a mesa se enganou")
                    }
                }
                #expect(state.wins.max()! <= options.goal)
            })
        }
    }

    /// As jogadas listadas são exatamente as aceitas.
    @Test func listsEveryLegalMove() throws {
        var every: [Move] = [.nextRound]
        for guest in Guest.allCases {
            for target in [nil, 0, 1, 2, 3] as [Int?] {
                every.append(.play(guest, on: target))
                every += Guest.allCases.map { .play(guest, on: target, guess: $0) }
            }
        }
        for seed in 0..<12 as Range<UInt64> {
            var state = try CorreioRules.newGame(options: Options(players: 3), seed: seed)
            var random = SeededGenerator(seed: seed)
            while true {
                let legal = CorreioRules.legalMoves(in: state)
                #expect(Set(legal) == Set(every.filter { !state.refuses($0) }))
                #expect(Set(legal).count == legal.count)
                guard let move = random.element(of: legal) else { break }
                state = state.after(move)
            }
        }
    }

    @Test func gossipGuesses() {
        let state = table([.gossip, .bully, .crush], drawn: .bride)
        let right = state.after(.play(.gossip, on: 1, guess: .bully))
        #expect(!right.isIn(1) && right.turn == 2 && right.log.last == .out(1, .bully))
        let wrong = state.after(.play(.gossip, on: 1, guess: .crush))
        #expect(wrong.isIn(1) && wrong.excluded[1] == 1 << 8)
        #expect(state.refuses(.play(.gossip, on: 1, guess: .gossip)))
        #expect(state.refuses(.play(.gossip, on: 1)) && state.refuses(.play(.gossip, on: 0, guess: .bully)))
    }

    @Test func neighborSeesOnlyForOneself() {
        let state = table([.neighbor, .bully, .crush], drawn: .bride).after(.play(.neighbor, on: 2))
        #expect(state.known(by: 0, of: 2) == .crush)
        #expect(CorreioRules.observation(of: state, for: Seat(1)).table.known(by: 0, of: 2) == nil)
        // Quem foi visto sabe que foi.
        #expect(CorreioRules.observation(of: state, for: Seat(2)).table.known(by: 0, of: 2) == .crush)
    }

    @Test func bullyCompares() {
        let state = table([.bully, .neighbor, .crush], drawn: .dancer)
        let won = state.after(.play(.bully, on: 1))
        #expect(!won.isIn(1) && won.isIn(0))
        // A mesa sabe que quem ficou tem mais que 2.
        #expect(won.excluded[0] & 0b111 == 0b111)
        let lost = state.after(.play(.bully, on: 2))
        #expect(!lost.isIn(0) && lost.log.last == .out(0, .dancer))
        let tie = table([.bully, .dancer], drawn: .dancer).after(.play(.bully, on: 1))
        #expect(tie.isIn(0) && tie.isIn(1) && tie.known(by: 1, of: 0) == .dancer)
    }

    @Test func godmotherProtectsUntilTheNextTurn() {
        var state = table([.godmother, .neighbor, .bully], drawn: .bride, deck: [.gossip, .gossip, .gossip, .neighbor])
            .after(.play(.godmother))
        #expect(state.isProtected(0) && state.targets(of: .neighbor) == [2])
        state = state.after(.play(.neighbor, on: 2))
        #expect(state.targets(of: .bully) == [1])
        state = state.after(.play(.gossip, on: 1, guess: .crush))
        #expect(state.turn == 0 && !state.isProtected(0))
    }

    @Test func everyoneProtected() {
        var state = table([.bully, .crush, .bride], drawn: .dancer)
        state.protected = [false, true, true]
        // A dança só pode ser consigo; o valentão fica sem ter com quem brigar.
        #expect(CorreioRules.legalMoves(in: state) == [.play(.bully), .play(.dancer, on: 0)])
        #expect(state.after(.play(.bully)).isIn(0))
    }

    @Test func dancerForcesADiscard() {
        let state = table([.dancer, .crush, .bully], drawn: .gossip, deck: [.gossip, .neighbor])
        #expect(!state.after(.play(.dancer, on: 1)).isIn(1))
        let other = state.after(.play(.dancer, on: 2))
        #expect(other.guest(of: 2) == .neighbor && other.discardedGuests(of: 2) == [.bully])
        #expect(state.after(.play(.dancer, on: 0)).guest(of: 0) == .neighbor)
        #expect(!table([.dancer, .bully], drawn: .crush).after(.play(.dancer, on: 0)).isIn(0))
    }

    @Test func dancerTakesTheHiddenCardWhenTheDeckIsEmpty() {
        let state = table([.dancer, .bully], drawn: .gossip, deck: [], aside: .crush).after(.play(.dancer, on: 1))
        #expect(state.guest(of: 1) == .crush && state.asideGuest == nil)
        #expect(state.phase == .roundOver && state.roundWinners == [1])
    }

    @Test func courierSwapsHandsAndWhatIsKnown() {
        var state = table([.courier, .crush, .bully], drawn: .gossip)
        state.known[2 * 3 + 1] = 8
        state = state.after(.play(.courier, on: 1))
        #expect(state.guest(of: 0) == .crush && state.guest(of: 1) == .gossip)
        #expect(state.known(by: 0, of: 1) == .gossip && state.known(by: 1, of: 0) == .crush)
        #expect(state.known(by: 2, of: 0) == .crush && state.known(by: 2, of: 1) == nil)
    }

    @Test func brideRunsFromDancerAndCourier() {
        for guest in [Guest.dancer, .courier] {
            let state = table([.bride, .gossip], drawn: guest)
            #expect(CorreioRules.legalMoves(in: state) == [.play(.bride)])
        }
        #expect(CorreioRules.legalMoves(in: table([.bride, .gossip], drawn: .crush)) == [.play(.bride), .play(.crush)])
    }

    @Test func droppingTheCrushIsFatal() {
        let state = table([.crush, .gossip, .bully], drawn: .gossip).after(.play(.crush))
        #expect(!state.isIn(0) && state.turn == 1)
    }

    @Test func knowledgeEndsWhenTheCardIsPlayed() {
        var state = table([.gossip, .neighbor, .bully], drawn: .bride)
        state.known[1 * 3 + 0] = 1
        #expect(state.after(.play(.bride)).known(by: 1, of: 0) == .gossip)
        #expect(state.after(.play(.gossip, on: 1, guess: .crush)).known(by: 1, of: 0) == nil)
    }

    @Test func tiesAtTheEnd() {
        for (breaksTies, winners) in [(true, [1]), (false, [0, 1])] {
            var state = table([.godmother, .dancer], drawn: .dancer, deck: [], options: Options(length: .long, breaksTies: breaksTies))
            state.totals = [0, 6]
            state = state.after(.play(.godmother))
            #expect(state.roundWinners == winners && state.phase == .roundOver)
        }
    }

    @Test func matchGoesToTheGoal() {
        var state = table([.gossip, .crush], drawn: .bride, options: Options(length: .short))
        state.wins = [2, 0]
        state = state.after(.play(.gossip, on: 1, guess: .crush))
        #expect(state.phase == .over && CorreioRules.status(of: state) == .finished(.won(by: [Seat(0)])))
        #expect((2...4).map { Options(players: $0, length: .long).goal } == [7, 5, 4])
    }

    @Test func winnerStartsTheNextRound() {
        let state = table([.gossip, .crush, .gossip], drawn: .bride, deck: []).after(.play(.gossip, on: 2, guess: .crush))
        #expect(state.roundWinners == [1] && CorreioRules.seatToMove(in: state) == Seat(0))
        let next = state.after(.nextRound)
        #expect(next.turn == 1 && next.round == 2 && next.wins == [0, 1, 0] && next.log.isEmpty)
    }

    @Test func twoPlayersSetThreeAside() throws {
        let open = try CorreioRules.newGame(options: Options(players: 2), seed: 3)
        #expect(open.openGuests.count == 3 && open.deckCount == 9)
        let closed = try CorreioRules.newGame(options: Options(players: 2, opensThree: false), seed: 3)
        #expect(closed.openGuests.isEmpty && closed.deckCount == 12)
    }

    @Test func seedIsStableForever() throws {
        var state = try CorreioRules.newGame(options: Options(), seed: 2026)
        var random = SeededGenerator(seed: 1), moves = 0
        while let move = random.element(of: CorreioRules.legalMoves(in: state)) {
            state = state.after(move)
            moves += 1
        }
        #expect(state.wins == [1, 0, 2, 1] && moves == 40)
    }
}
