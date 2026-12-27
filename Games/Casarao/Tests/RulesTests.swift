import SuiteCore
import SuiteTestSupport
import Testing
@testable import CasaraoRules

typealias State = CasaraoRules.State
typealias Move = CasaraoRules.Move
typealias Options = CasaraoOptions
typealias Phase = CasaraoRules.Phase

let everyVariant: [Options] = Options.playerRange.map { Options(players: $0) } + [
    Options(players: 3, walking: .free), Options(players: 5, walking: .free, canStay: false),
    Options(players: 4, canStay: false), Options(players: 6, canStay: false, hasPassages: false),
]

/// Uma jogada ao acaso, com uma acusação de vez em quando.
func anyMove(_ state: State, _ random: inout SeededGenerator) -> Move? {
    if state.decider == state.turn, state.phase != .over, random.chance(1, in: 60) {
        return .accuse(Theory(random.element(of: Clue.suspects)!, random.element(of: Clue.tools)!, random.element(of: Clue.rooms)!))
    }
    return random.element(of: CasaraoRules.legalMoves(in: state))
}

/// Uma mesa montada à mão. `hands` diz as cartas de cada lugar; as três que faltam são a solução.
func table(_ hands: [[Int]], options: Options? = nil) -> State {
    var state = State(options: options ?? Options(players: hands.count), seed: 1)
    state.holder = Array(repeating: State.solution, count: Clue.count)
    for (seat, hand) in hands.enumerated() { for card in hand { state.holder[card] = Int8(seat) } }
    state.handCounts = hands.map(\.count)
    precondition(state.solution != nil)
    state.turn = 0
    return state
}

/// Solução: 0, 6 e 12. O lugar 1 tem as pessoas e um objeto; o 2, os outros objetos e dois cômodos.
let sorted = table([[15, 16, 17, 18, 19, 20], [1, 2, 3, 4, 5, 7], [8, 9, 10, 11, 13, 14]])

extension State {
    func after(_ moves: Move..., sourceLocation: SourceLocation = #_sourceLocation) -> State {
        moves.reduce(self) { state, move in
            guard let next = CasaraoRules.applying(move, to: state) else {
                Issue.record("ilegal: \(move)", sourceLocation: sourceLocation)
                return state
            }
            return next
        }
    }
    func refuses(_ move: Move) -> Bool { CasaraoRules.applying(move, to: self) == nil }
    /// Quem joga está neste cômodo, pronto para perguntar.
    func inside(_ room: Int) -> State {
        var next = self
        next.places[pawns[turn]] = .room(room)
        next.phase = .ask
        return next
    }
}

@Suite struct HouseTests {
    @Test func doorsJoinRoomsToHalls() {
        #expect(House.corners.count == 9)
        for door in House.doors {
            #expect(House.room(at: door.inside) == door.room && House.isHall(door.outside))
            #expect(House.size.neighbors(of: door.inside).contains(door.outside))
        }
        for start in House.starts { #expect(House.contains(start) && start.room == nil) }
        #expect(Set(House.starts).count == 6)
        // Cada cômodo é um retângulo cheio.
        for (room, corners) in House.corners.enumerated() {
            for row in corners.first.row...corners.last.row {
                for column in corners.first.column...corners.last.column { #expect(House.room(at: GridPoint(row, column)) == room) }
            }
        }
    }

    @Test func everythingIsWithinReach() {
        let halls = House.size.points.filter(House.isHall).count
        for start in House.starts + (0..<9).map(Place.room) {
            let steps = House.steps(from: start)
            #expect(steps.count == halls + 9)
            #expect((0..<9).allSatisfy { steps[.room($0)] != nil })
        }
        #expect(House.passages.allSatisfy { House.passages[$0.value] == $0.key })
    }

    @Test func countsStepsAsAPersonWould() {
        // Da cozinha à varanda: sai pela porta de baixo, um ladrilho ao lado, entra.
        #expect(House.steps(from: .room(0))[.room(4)] == 3)
        #expect(House.steps(from: .hall(GridPoint(3, 0)))[.hall(GridPoint(3, 5))] == 5)
        // Não se atravessa um cômodo.
        #expect(House.steps(from: .hall(GridPoint(3, 19)))[.hall(GridPoint(3, 20))] == 1)
        #expect(House.steps(from: .room(0), limit: 2)[.room(4)] == nil)
    }
}

@Suite struct RulesTests {
    @Test(arguments: everyVariant) func followsTheContract(options: Options) throws {
        for seed in 0..<6 as Range<UInt64> {
            try checkRules(CasaraoRules.self, options: options, seed: seed, maxMoves: 200, choose: anyMove, invariant: { state in
                #expect(state.solution != nil && state.handCounts.reduce(0, +) == 18)
                for seat in 0..<state.players { #expect(state.hand(of: seat).count == state.handCounts[seat]) }
                #expect(state.handCounts.max()! - state.handCounts.min()! <= 1)
                #expect(state.places.allSatisfy(House.contains))
                #expect(state.winner != nil || !state.isOut[state.turn])
                if case .answer(let seat) = state.phase { #expect(!state.answers(of: seat).isEmpty && seat != state.turn) }
                if state.phase == .ask { #expect(state.place(of: state.turn).room != nil) }
            })
        }
    }

    @Test func seedIsStableForever() throws {
        var state = try CasaraoRules.newGame(options: Options(), seed: 2026), random = SeededGenerator(seed: 3)
        #expect(state.solution!.clues.map(\.rawValue) == [3, 7, 19] && state.pawns == [5, 4, 2, 0] && state.dice == [6, 3] && state.turn == 3)
        for _ in 0..<60 { state = state.after(anyMove(state, &random)!) }
        #expect(state.inquiries.count == 2 && state.dice == [1, 2])
    }

    @Test func listsEveryLegalMove() throws {
        for seed in 0..<6 as Range<UInt64> {
            var state = try CasaraoRules.newGame(options: everyVariant[Int(seed)], seed: seed), random = SeededGenerator(seed: seed)
            for _ in 0..<60 where state.phase != .over {
                var every: [Move] = [.stay, .end] + Clue.all.map(Move.show)
                every += (0..<9).map { .go(.room($0)) } + House.size.points.map { .go(.hall($0)) }
                every += Clue.all.flatMap { a in Clue.all.map { .ask(a, $0) } }
                #expect(Set(every.filter { !state.refuses($0) }) == Set(CasaraoRules.legalMoves(in: state)))
                state = state.after(anyMove(state, &random)!)
            }
        }
        let opening = sorted
        #expect(opening.refuses(.accuse(Theory(Clue.tools[0], Clue.tools[0], Clue.rooms[0]))))
        #expect(opening.refuses(.accuse(Theory(Clue(rawValue: -3), Clue.tools[0], Clue.rooms[0]))))
        #expect(opening.refuses(.go(.room(12))) && opening.refuses(.go(.hall(GridPoint(-1, 4)))))
    }

    @Test func diceLimitTheWalk() {
        var state = sorted
        state.places[state.pawns[0]] = .hall(GridPoint(3, 0))
        state.dice = [1, 1]
        #expect(state.refuses(.go(.hall(GridPoint(3, 3)))) && !state.refuses(.go(.hall(GridPoint(3, 2)))))
        #expect(state.refuses(.go(.hall(GridPoint(3, 0)))), "ficar é outra jogada")
        #expect(state.after(.go(.hall(GridPoint(3, 2)))).phase == .close, "no corredor não se pergunta")
        state.dice = [1, 2]
        #expect(state.after(.go(.room(4))).phase == .ask)
    }

    @Test func passagesIgnoreTheDice() {
        var state = sorted
        state.places[state.pawns[0]] = .room(1)
        state.dice = [1, 1]
        let next = state.after(.go(.room(8)))
        #expect(next.log.last == .walked(0, to: .room(8), byPassage: true))
        var closed = table([[15, 16, 17, 18, 19, 20], [1, 2, 3, 4, 5, 7], [8, 9, 10, 11, 13, 14]],
                           options: Options(players: 3, hasPassages: false))
        closed.places[closed.pawns[0]] = .room(1)
        closed.dice = [1, 1]
        #expect(closed.refuses(.go(.room(8))))
    }

    @Test func freeWalkReachesEveryRoom() {
        let state = table([[15, 16, 17, 18, 19, 20], [1, 2, 3, 4, 5, 7], [8, 9, 10, 11, 13, 14]],
                          options: Options(players: 3, walking: .free))
        #expect(CasaraoRules.legalMoves(in: state).count == 10)
    }

    @Test func stayingAsksAgainOnlyWhenAllowed() {
        for canStay in [true, false] {
            var state = table([[15, 16, 17, 18, 19, 20], [1, 2, 3, 4, 5, 7], [8, 9, 10, 11, 13, 14]],
                              options: Options(players: 3, canStay: canStay))
            state.places[state.pawns[0]] = .room(2)
            #expect(state.after(.stay).phase == (canStay ? .ask : .close))
            // Quem foi trazido pode ficar em qualquer caso, mas só uma vez.
            state.called[state.pawns[0]] = true
            let next = state.after(.stay)
            #expect(next.phase == .ask && !next.called[next.pawns[0]])
        }
        #expect(sorted.after(.stay).phase == .close, "no corredor não há o que perguntar")
    }

    @Test func askingBringsTheSuspect() {
        let state = sorted.inside(3)
        let other = Clue.suspects.first { $0.index != state.pawns[0] }!
        let next = state.after(.ask(other, Clue.tools[0]))
        #expect(next.places[other.index] == .room(3) && next.called[other.index])
        // Perguntar de si mesmo não dá direito a ficar.
        let own = state.after(.ask(Clue.suspects[state.pawns[0]], Clue.tools[0]))
        #expect(!own.called[own.pawns[0]])
    }

    @Test func firstWithACardMustShowOne() {
        // 13 é do lugar 2; 0 e 6 são a solução. O lugar 1 passa.
        let one = sorted.inside(1).after(.ask(Clue.suspects[0], Clue.tools[0]))
        #expect(one.phase == .answer(2) && one.answers(of: 2) == [Clue(rawValue: 13)])
        #expect(one.inquiries[0].passed(players: 3) == [1])
        #expect(one.refuses(.end) && one.refuses(.show(Clue(rawValue: 14))) && one.refuses(.accuse(sorted.solution!)))
        let shown = one.after(.show(Clue(rawValue: 13)))
        #expect(shown.phase == .close && shown.inquiries[0].shown == Clue(rawValue: 13))
        // O lugar 1 tem a pessoa e o objeto: escolhe, e o 2 nem é perguntado.
        let two = sorted.inside(1).after(.ask(Clue(rawValue: 3), Clue(rawValue: 7)))
        #expect(two.phase == .answer(1) && two.answers(of: 1).count == 2 && two.inquiries[0].passed(players: 3) == [])
        // Ninguém tem: segue direto.
        let none = sorted.inside(0).after(.ask(Clue.suspects[0], Clue.tools[0]))
        #expect(none.phase == .close && none.inquiries[0].answerer == nil && none.inquiries[0].passed(players: 3) == [1, 2])
    }

    @Test func accusingEndsOrRemoves() {
        let right = sorted.after(.accuse(sorted.solution!))
        #expect(CasaraoRules.status(of: right) == .finished(.won(by: [Seat(0)])))
        let wrong = Theory(Clue.suspects[1], Clue.tools[0], Clue.rooms[0])
        let out = sorted.after(.accuse(wrong))
        #expect(out.isOut == [true, false, false] && out.turn == 1 && out.phase == .walk)
        // Quem errou ainda responde.
        var asked = out.inside(3)
        asked = asked.after(.ask(Clue.suspects[0], Clue.tools[0]))
        #expect(asked.phase == .answer(0))
        // Quando todos os outros erram, quem sobra vence.
        #expect(CasaraoRules.status(of: out.after(.accuse(wrong))) == .finished(.won(by: [Seat(2)])))
        // Quem errou sai da ordem das vezes.
        #expect(asked.after(.show(Clue(rawValue: 15)), .end, .stay, .end).turn == 1)
    }

    @Test func onlyWalkingCanBeUndone() {
        let state = sorted
        #expect(!CasaraoRules.reveals(.stay, from: state, to: state) && !CasaraoRules.reveals(.go(.room(0)), from: state, to: state))
        for move in [Move.end, .ask(Clue.suspects[0], Clue.tools[0]), .show(Clue.rooms[0]), .accuse(state.solution!)] {
            #expect(CasaraoRules.reveals(move, from: state, to: state))
        }
    }

    @Test func refusesInvalidOptions() {
        for players in [0, 2, 7] {
            #expect(throws: (any Error).self) { try CasaraoRules.newGame(options: Options(players: players), seed: 1) }
        }
    }
}
