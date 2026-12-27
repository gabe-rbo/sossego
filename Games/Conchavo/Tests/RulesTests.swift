import SuiteCore
import SuiteTestSupport
import Testing
@testable import ConchavoRules

typealias State = ConchavoRules.State
typealias Move = ConchavoRules.Move
typealias Options = ConchavoOptions

let everyVariant: [Options] = (2...6).map { Options(players: $0) } + [
    .quick, .dry, Options(players: 6, copies: 5, startingCoins: 0, forcedScandal: false),
    Options(players: 2, copies: 4, handicapsStarter: false),
]

/// Uma mesa montada à mão. O lugar 0 joga primeiro.
func table(_ hands: [[Role]], coins: [Int]? = nil, options: Options = Options(), deck: [Role] = Role.allCases) -> State {
    var options = options
    options.players = hands.count
    var state = try! ConchavoRules.newGame(options: options, seed: 1)
    state.hands = hands.map { Hand($0.map { Int8($0.rawValue) }) }
    state.deck = deck.map { Int8($0.rawValue) }
    state.coins = coins ?? hands.map { _ in 2 }
    state.turn = 0
    return state
}

extension State {
    /// Joga em sequência; todas precisam ser legais.
    func after(_ moves: Move..., sourceLocation: SourceLocation = #_sourceLocation) -> State {
        moves.reduce(self) { state, move in
            guard let next = ConchavoRules.applying(move, to: state) else {
                Issue.record("ilegal: \(move)", sourceLocation: sourceLocation)
                return state
            }
            return next
        }
    }
    func roles(_ seat: Int) -> [Role] { hands[seat].roles.compactMap { $0 } }
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for (index, options) in everyVariant.enumerated() {
            for seed in 0..<40 as Range<UInt64> {
                try checkRules(ConchavoRules.self, options: options, seed: seed + UInt64(index) * 1000, maxMoves: 400,
                               choose: { state, random in random.element(of: ConchavoRules.legalMoves(in: state)) }) { state in
                    // Cada papel tem sempre o mesmo número de cartas na mesa.
                    for role in Role.allCases {
                        let value = Int8(role.rawValue)
                        let count = state.deck.count { $0 == value } + state.hands.reduce(0) { $0 + $1.roles.count { $0 == role } }
                            + state.fallenCount(role) + (state.drawn == value ? 1 : 0)
                        #expect(count == options.copies)
                    }
                    #expect(state.coins.allSatisfy { $0 >= 0 })
                    #expect((state.phase == .over) == (state.alive.count == 1))
                    #expect((state.decider == nil) == (state.phase == .over))
                    if let decider = state.decider { #expect(state.isAlive(decider)) }
                }
            }
        }
    }

    @Test func simpleIncome() {
        let state = table([[.lawyer, .lawyer], [.seer, .seer]]).after(.act(.work))
        #expect(state.coins == [3, 2] && state.turn == 1 && state.phase == .act)
    }

    /// Qualquer um pode barrar a vaquinha, e fica com uma moeda.
    @Test func potluck() {
        let start = table([[.lawyer, .lawyer], [.seer, .seer], [.trickster, .seer]])
        #expect(start.after(.act(.potluck), .pass, .pass).coins == [4, 2, 2])
        let blocked = start.after(.act(.potluck), .pass, .block)
        #expect(blocked.phase == .challengeBlock && blocked.responder == 0)
        #expect(blocked.after(.pass, .pass).coins == [2, 2, 3])
        // Duvidar de quem tem custa um aliado, e a barreira vale.
        let wrong = blocked.after(.challenge)
        #expect(wrong.phase == .lose(0, then: .stop))
        #expect(wrong.after(.lose(0)).coins == [2, 2, 3])
        // Quem barrou sem ter perde um aliado, e a vaquinha rende.
        let bluff = start.after(.act(.potluck), .block, .pass, .challenge)
        #expect(bluff.phase == .lose(1, then: .resolve))
        #expect(bluff.after(.lose(0)).coins == [4, 2, 2])
        var dry = start
        dry = table([[.lawyer, .lawyer], [.trickster, .seer]], options: .dry).after(.act(.potluck), .block, .pass)
        #expect(dry.coins == [2, 2])
    }

    @Test func taxTakesFromTheTableAndFromSomeone() {
        let start = table([[.treasurer, .lawyer], [.seer, .seer]], coins: [2, 5])
        #expect(start.after(.act(.tax, on: 1), .pass).coins == [5, 4])
        #expect(table([[.treasurer, .lawyer], [.seer, .seer]], coins: [2, 0]).after(.act(.tax, on: 1), .pass).coins == [4, 0])
    }

    /// Quem mostra a carta troca por outra do monte.
    @Test func provenClaimsAreReplaced() {
        let start = table([[.treasurer, .treasurer], [.seer, .seer]], deck: [.lawyer])
        let state = start.after(.act(.tax, on: 1), .challenge)
        #expect(state.phase == .lose(1, then: .block))
        #expect(state.roles(0).sorted { $0.rawValue < $1.rawValue } == [.treasurer, .lawyer] || state.roles(0) == [.treasurer, .treasurer])
        #expect(state.after(.lose(1)).coins == [5, 1])
    }

    @Test func liarsLoseAndGetThePaymentBack() {
        let start = table([[.treasurer, .lawyer], [.seer, .seer], [.seer, .lawyer]], coins: [5, 2, 2])
        let state = start.after(.act(.denounce, on: 1), .pass, .challenge)
        #expect(state.phase == .lose(0, then: .endTurn))
        let end = state.after(.lose(1))
        #expect(end.coins == [5, 2, 2] && end.roles(0) == [.treasurer] && end.turn == 1)
        #expect(end.fallenRoles(of: 0) == [.lawyer])
    }

    @Test func lawyersStopReports() {
        let start = table([[.reporter, .lawyer], [.lawyer, .seer]], coins: [5, 2])
        let stopped = start.after(.act(.denounce, on: 1), .pass, .block, .pass)
        #expect(stopped.coins == [1, 4] && stopped.alive.count == 2 && stopped.turn == 1)
        #expect(start.after(.act(.denounce, on: 1), .pass, .pass).phase == .lose(1, then: .endTurn))
    }

    /// Duvidar de uma denúncia verdadeira e não se defender custa os dois aliados.
    @Test func doubleLoss() {
        let start = table([[.reporter, .lawyer], [.treasurer, .seer]], coins: [4, 2])
        let state = start.after(.act(.denounce, on: 1), .challenge, .lose(0))
        #expect(state.phase == .block && state.responder == 1)
        #expect(state.after(.pass).phase == .over)
        #expect(state.after(.block, .challenge).phase == .over)
    }

    @Test func swindlesTakeAtMostTwo() {
        let start = table([[.trickster, .lawyer], [.seer, .seer], [.lawyer, .lawyer]], coins: [2, 1, 0])
        #expect(start.after(.act(.swindle, on: 1), .pass, .pass, .pass).coins == [3, 0, 0])
        #expect(ConchavoRules.applying(.act(.swindle, on: 2), to: start) == nil)
        let blocked = start.after(.act(.swindle, on: 1), .pass, .pass, .block)
        #expect(blocked.phase == .challengeBlock)
        #expect(blocked.after(.pass, .pass).coins == [2, 1, 0])
    }

    @Test func fortuneShowsOneCard() {
        let start = table([[.seer, .lawyer], [.seer, .seer]], deck: [.reporter])
        let state = start.after(.act(.fortune), .pass)
        #expect(state.phase == .fortune && state.drawnRole == .reporter && state.coins[0] == 3)
        #expect(state.after(.keep(nil)).roles(0) == [.seer, .lawyer])
        let swapped = state.after(.keep(1))
        #expect(swapped.roles(0) == [.seer, .reporter] && swapped.deck == [Int8(Role.lawyer.rawValue)])
    }

    @Test func scandalsCannotBeStoppedAndBecomeMandatory() {
        let hands: [[Role]] = [[.seer, .lawyer], [.lawyer, .lawyer]]
        #expect(table(hands, coins: [7, 2]).after(.act(.scandal, on: 1)).phase == .lose(1, then: .endTurn))
        #expect(ConchavoRules.legalMoves(in: table(hands, coins: [10, 2])) == [.act(.scandal, on: 1)])
        #expect(ConchavoRules.legalMoves(in: table(hands, coins: [10, 2], options: Options(forcedScandal: false))).count > 1)
        #expect(ConchavoRules.applying(.act(.scandal, on: 1), to: table(hands, coins: [6, 2])) == nil)
    }

    @Test func theLastOneStandingWins() {
        var start = table([[.reporter, .lawyer], [.seer, .seer]], coins: [7, 2])
        _ = start.hands[1].remove(at: 0)
        let state = start.after(.act(.scandal, on: 1))
        #expect(ConchavoRules.status(of: state) == .finished(.won(by: [Seat(0)])))
        #expect(ConchavoRules.legalMoves(in: state).isEmpty)
    }

    @Test func undoStopsAtWhatWasSeen() throws {
        var match = try Match<ConchavoRules>(options: Options(players: 2), seed: 3)
        while match.state.turn != 0 || match.state.phase != .act {
            let move: Move = match.state.phase == .act ? .act(.work) : .pass
            let played = match.play(move, by: match.state.decider == 0 ? .human : .computer)
            #expect(played)
        }
        match.play(.act(.tax, on: 1))
        #expect(match.canUndo)
        match.play(.pass, by: .computer)
        #expect(!match.canUndo)
    }

    @Test func seedIsStableForever() throws {
        var state = try ConchavoRules.newGame(options: Options(players: 5), seed: 2026)
        var random = SeededGenerator(seed: 1), moves = 0
        while let move = random.element(of: ConchavoRules.legalMoves(in: state)) {
            state = ConchavoRules.applying(move, to: state)!
            moves += 1
        }
        #expect(state.alive == [4] && moves == 33)
    }
}
