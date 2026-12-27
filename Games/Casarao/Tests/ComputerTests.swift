import SuiteCore
import Testing
@testable @_spi(Tuning) import CasaraoRules

enum Arena {
    /// Quem vence, com um nível em cada lugar.
    static func play(_ options: Options, seed: UInt64, _ levels: [ComputerLevel],
                     each: (State, Move) throws -> Void = { _, _ in }) throws -> State {
        var state = try CasaraoRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7), moves = 0
        while let seat = CasaraoRules.seatToMove(in: state) {
            let move = try CasaraoComputer(level: levels[seat.index]).chooseMove(
                from: CasaraoRules.observation(of: state, for: seat), seat: seat, random: &random)
            try each(state, move)
            state = try #require(CasaraoRules.applying(move, to: state), "jogada ilegal: \(move)")
            moves += 1
            try #require(moves < 3000, "a partida não acaba")
        }
        return state
    }
}

@Suite struct CaseFileTests {
    /// O que o caderno conclui nunca contradiz as cartas de verdade, em nenhum lugar e nenhum momento.
    @Test(arguments: 0..<30) func neverMisleads(seed: UInt64) throws {
        let options = everyVariant[Int(seed) % everyVariant.count]
        var state = try CasaraoRules.newGame(options: options, seed: seed), random = SeededGenerator(seed: seed)
        for step in 0..<240 where state.phase != .over {
            state = state.after(anyMove(state, &random)!)
            guard step % 6 == 0, state.phase != .over else { continue }
            for seat in 0..<state.players {
                let file = CaseFile(state.redacted(for: seat), seat: seat)
                #expect(!file.isBroken)
                for clue in Clue.all {
                    let owner = state.holder[clue.rawValue]
                    #expect(owner == State.solution ? file.canBeSolution(clue) : file.canOwn(clue, Int(owner)))
                }
                #expect(file.allows(state.solution!))
            }
        }
    }

    /// Mundos sorteados respeitam mãos, respostas e recusas, conferidos direto no histórico.
    @Test(arguments: 0..<12) func worldsFitTheHistory(seed: UInt64) throws {
        var state = try CasaraoRules.newGame(options: everyVariant[Int(seed) % everyVariant.count], seed: seed)
        var random = SeededGenerator(seed: seed)
        for _ in 0..<90 where state.phase != .over { state = state.after(anyMove(state, &random)!) }
        guard state.phase != .over else { return }
        let me = 1, worlds = CaseFile(state.redacted(for: me), seat: me).worlds(40, random: &random)
        #expect(!worlds.isEmpty)
        for world in worlds {
            for seat in 0..<state.players { #expect(world.count { $0 == UInt8(seat) } == state.handCounts[seat]) }
            for kind in Clue.Kind.allCases { #expect(Clue.of(kind).count { world[$0.rawValue] == UInt8(state.players) } == 1) }
            for clue in state.hand(of: me) { #expect(world[clue.rawValue] == UInt8(me)) }
            for inquiry in state.inquiries {
                for seat in inquiry.passed(players: state.players) {
                    #expect(inquiry.theory.clues.allSatisfy { world[$0.rawValue] != UInt8(seat) })
                }
                if let seat = inquiry.answerer { #expect(inquiry.theory.clues.contains { world[$0.rawValue] == UInt8(seat) }) }
                if inquiry.asker == me, let shown = inquiry.shown { #expect(world[shown.rawValue] == UInt8(inquiry.answerer!)) }
            }
            for accusation in state.accusations {
                #expect(!accusation.theory.clues.allSatisfy { world[$0.rawValue] == UInt8(state.players) })
            }
        }
    }

    /// Um segundo juiz: em uma mesa quase resolvida, testa todas as divisões das cartas que faltam.
    @Test(arguments: 0..<20) func agreesWithBruteForce(seed: UInt64) throws {
        var random = SeededGenerator(seed: seed &+ 500)
        var state = try CasaraoRules.newGame(options: Options(players: 3), seed: seed)
        for _ in 0..<70 where state.phase != .over { state = state.after(random.element(of: CasaraoRules.legalMoves(in: state))!) }
        try #require(state.phase != .over)
        // Mostra ao lugar 0 quase tudo; sobram oito cartas sem dono conhecido.
        let view = state.redacted(for: 0)
        var known = view
        let unseen = Clue.all.filter { view.holder[$0.rawValue] == State.hidden && state.holder[$0.rawValue] != State.solution }
        for clue in random.shuffled(unseen).dropFirst(5) { known.holder[clue.rawValue] = state.holder[clue.rawValue] }
        let open = known.holder.indices.filter { known.holder[$0] == State.hidden }
        var answers: Set<Theory> = []
        func fill(_ index: Int, _ holder: [Int8]) {
            guard index < open.count else {
                let solution = Clue.all.filter { holder[$0.rawValue] == State.solution }
                guard solution.map(\.kind) == Clue.Kind.allCases,
                      (0..<3).allSatisfy({ seat in holder.count { $0 == Int8(seat) } == state.handCounts[seat] }),
                      state.inquiries.allSatisfy({ inquiry in
                          func has(_ seat: Int) -> Bool { inquiry.theory.clues.contains { holder[$0.rawValue] == Int8(seat) } }
                          if inquiry.asker == 0, let shown = inquiry.shown, holder[shown.rawValue] != Int8(inquiry.answerer!) { return false }
                          return !inquiry.passed(players: 3).contains(where: has) && inquiry.answerer.map(has) ?? true
                      }) else { return }
                answers.insert(Theory(solution[0], solution[1], solution[2]))
                return
            }
            for owner in [1, 2, State.solution] as [Int8] {
                var next = holder
                next[open[index]] = owner
                fill(index + 1, next)
            }
        }
        fill(0, known.holder)
        let file = CaseFile(known, seat: 0)
        for suspect in Clue.suspects {
            for tool in Clue.tools {
                for room in Clue.rooms {
                    let theory = Theory(suspect, tool, room)
                    #expect(file.allows(theory, nodes: 100_000) == answers.contains(theory))
                }
            }
        }
    }

    @Test func readsBetweenTheLines() {
        // O lugar 2 mostrou algo ao 1; o lugar 0 tem duas das três, então sabe qual foi.
        var state = sorted
        state.turn = 1
        state = state.inside(3).after(.ask(Clue(rawValue: 0), Clue(rawValue: 8)))
        #expect(state.phase == .answer(2))
        state = state.after(.show(Clue(rawValue: 8)))
        var view = state.redacted(for: 0)
        #expect(view.inquiries[0].shown == nil)
        #expect(!CaseFile(view, seat: 0).isOwned(Clue(rawValue: 8), by: 2), "ainda podia ser a pessoa 0")
        view.holder[0] = State.solution
        #expect(CaseFile(view, seat: 0).isOwned(Clue(rawValue: 8), by: 2))
    }
}

@Suite(.serialized) struct ComputerTests {
    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        let levels: [ComputerLevel] = [.casual, .iniciante, .intermediario, .forte, .mestre, .casual]
        #expect(try Arena.play(options, seed: 9, levels).winner != nil)
    }

    /// Um lugar do nível de cima contra dois do nível de baixo, em rodízio. Iguais, venceria um terço.
    @Test func levelsClimb() async throws {
        let levels = ComputerLevel.allCases
        for (weak, strong) in zip(levels, levels.dropFirst()) {
            let games = strong == .mestre ? 240 : 360
            let wins = try await withThrowingTaskGroup(of: Int.self) { group in
                for lane in 0..<3 {
                    group.addTask {
                        try stride(from: lane, to: games, by: 3).reduce(0) { sum, game in
                            var seats = Array(repeating: weak, count: 3)
                            seats[lane] = strong
                            return try sum + (Arena.play(Options(players: 3), seed: UInt64(game / 3), seats).winner == lane ? 1 : 0)
                        }
                    }
                }
                return try await group.reduce(0, +)
            }
            let rate = Double(wins) / Double(games), error = (2.0 / 9 / Double(games)).squareRoot()
            #expect(rate > 1.0 / 3 + 1.8 * error, "\(strong) x \(weak): \(rate)")
        }
    }

    /// Do casual para cima, só acusa com certeza.
    @Test(arguments: [ComputerLevel.casual, .intermediario, .forte, .mestre]) func neverAccusesWrongly(level: ComputerLevel) throws {
        for seed in 0..<6 as Range<UInt64> {
            let end = try Arena.play(Options(players: 3), seed: seed, Array(repeating: level, count: 3))
            #expect(end.accusations.count == 1 && end.accusations[0].theory == end.solution)
        }
    }

    /// Trocar o que o lugar não vê não muda a decisão de nenhum nível.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 4), checked = 0
        _ = try Arena.play(Options(players: 4), seed: 21, Array(repeating: .casual, count: 4)) { state, _ in
            let me = state.decider!
            let moves = try [state, reimagined(state, for: me, &random)].map {
                var random = SeededGenerator(seed: 77)
                return try CasaraoComputer(level: level).chooseMove(
                    from: CasaraoRules.observation(of: $0, for: Seat(me)), seat: Seat(me), random: &random)
            }
            #expect(moves[0] == moves[1])
            checked += 1
        }
        #expect(checked > 10)
    }

    /// Mostra outra vez a mesma carta a quem já a viu.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre]) func repeatsWhatWasSeen(level: ComputerLevel) throws {
        var state = sorted.inside(1).after(.ask(Clue(rawValue: 3), Clue(rawValue: 6)), .show(Clue(rawValue: 3)), .end)
        state = state.after(.stay, .end, .stay, .end).inside(1).after(.ask(Clue(rawValue: 3), Clue(rawValue: 7)))
        var random = SeededGenerator(seed: 1)
        let move = try CasaraoComputer(level: level).chooseMove(
            from: CasaraoRules.observation(of: state, for: Seat(1)), seat: Seat(1), random: &random)
        #expect(move == .show(Clue(rawValue: 3)))
    }
}

@Suite struct NotebookTests {
    /// Nenhuma anotação contradiz as cartas, e cada modo anota ao menos o que o anterior anota.
    @Test(arguments: 0..<24) func notesAreTrue(seed: UInt64) throws {
        var state = try CasaraoRules.newGame(options: everyVariant[Int(seed) % everyVariant.count], seed: seed)
        var random = SeededGenerator(seed: seed)
        for _ in 0..<150 where state.phase != .over {
            state = state.after(anyMove(state, &random)!)
            let notes = [CasaraoOptions.Notebook.blank, .facts, .deductions].map { state.notes($0) }
            for clue in Clue.all {
                let owner = state.holder[clue.rawValue] == State.solution ? state.players : Int(state.holder[clue.rawValue])
                for column in 0...state.players {
                    let marks = notes.map { $0[clue.rawValue][column] }
                    for mark in marks {
                        if mark == .yes { #expect(owner == column) }
                        if mark == .no { #expect(owner != column) }
                    }
                    for (less, more) in zip(marks, marks.dropFirst()) where less == .yes || less == .no { #expect(more == less) }
                }
            }
        }
    }

    /// O caderno vazio não conta nem o que a pessoa viu; o de fatos não mostra o que ela não viu.
    @Test func modesDiffer() {
        let state = sorted.inside(1).after(.ask(Clue.suspects[0], Clue.tools[0]), .show(Clue(rawValue: 13)))
        #expect(state.notes(.blank)[13] == [.no, .none, .none, .none])
        #expect(state.notes(.facts)[13] == [.no, .no, .yes, .no])
        #expect(state.notes(.facts)[0] == [.no, .no, .none, .none])
        // De fora, só se sabe que o lugar mostrou uma das três.
        var other = sorted
        other.turn = 1
        other = other.inside(1).after(.ask(Clue.suspects[0], Clue.tools[0]), .show(Clue(rawValue: 13)))
        #expect([0, 6, 13].allSatisfy { other.notes(.facts)[$0][2] == .maybe })
    }
}
