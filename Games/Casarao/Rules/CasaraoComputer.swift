import Foundation
import SuiteCore

/// O que muda de um nível para outro. Nenhum vê mais do que a pessoa veria no mesmo lugar.
@_spi(Tuning) public struct CasaraoSkill: Sendable {
    /// De cada dez vezes que alguém diz não ter nada, quantas ele nota.
    public var notices = 10
    /// Conta que quem mostrou uma carta a outra pessoa tem uma das três.
    public var usesAnswers = true
    /// Conta quantas cartas cada um tem.
    public var counts = true
    /// Divisões de cartas imaginadas para escolher a pergunta. Com zero, pergunta pelo que ainda não sabe.
    public var worlds = 0
    /// Acusa quando sobram até tantas respostas, no palpite.
    public var guessesAt = 1
    /// Mostra de preferência o que a pessoa já viu, e depois o que já mostrou a outros.
    public var hides = false

    public init() {}

    public static func of(_ level: ComputerLevel) -> CasaraoSkill {
        var skill = CasaraoSkill()
        switch level {
        case .iniciante:
            skill.notices = 0
            skill.usesAnswers = false
            skill.counts = false
            skill.guessesAt = 4
        case .casual:
            skill.notices = 5
            skill.usesAnswers = false
            skill.counts = false
        case .intermediario:
            skill.usesAnswers = false
            skill.hides = true
        case .forte:
            skill.hides = true
        case .mestre:
            skill.worlds = 300
            skill.hides = true
        }
        return skill
    }
}

public struct CasaraoComputer: ComputerPlayer {
    public typealias Rules = CasaraoRules

    private let skill: CasaraoSkill

    public init(level: ComputerLevel) { skill = .of(level) }
    @_spi(Tuning) public init(skill: CasaraoSkill) { self.skill = skill }

    public func chooseMove(
        from observation: Rules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> Rules.Move {
        let table = observation.table, me = seat.index
        if case .answer = table.phase { return .show(answer(table, me, &random)) }
        // O sorteio do que ele nota é sempre o mesmo para a mesma pergunta: ele não se lembra depois.
        let notices = skill.notices
        let file = CaseFile(table, seat: me, attention: .init(
            noticesPass: { index, other in (index &* 7 &+ other &* 3 &+ me &* 5) % 10 < notices },
            usesAnswers: skill.usesAnswers, counts: skill.counts))
        let worlds = skill.worlds > 0 ? file.worlds(skill.worlds, random: &random) : []
        if let theory = verdict(file, worlds, &random) { return .accuse(theory) }
        switch table.phase {
        case .walk: return walk(table, me, file, worlds, &random)
        case .ask:
            guard let room = table.place(of: me).room else { return .end }
            let choice = question(in: room, table, me, file, worlds, &random)
            return .ask(choice.suspect, choice.tool)
        default: return .end
        }
    }

    // MARK: Acusar

    private func verdict(_ file: CaseFile, _ worlds: [[UInt8]], _ random: inout SeededGenerator) -> Theory? {
        if let answer = file.answer { return answer }
        if skill.guessesAt > 1 {
            let left = file.theories()
            return left.count <= skill.guessesAt ? random.element(of: left) : nil
        }
        guard let first = worlds.first.map({ theory(of: $0, file.players) }),
              worlds.allSatisfy({ theory(of: $0, file.players) == first }) else { return nil }
        // Só com certeza: nenhuma outra resposta pode caber no que se sabe.
        return file.theories().contains { $0 != first && file.allows($0) } ? nil : first
    }

    private func theory(of world: [UInt8], _ players: Int) -> Theory {
        let clues = world.indices.filter { world[$0] == UInt8(players) }.map { Clue(rawValue: $0) }
        return Theory(clues[0], clues[1], clues[2])
    }

    // MARK: Perguntar

    /// A melhor pergunta neste cômodo e quanto ela deve ensinar.
    private func question(
        in room: Int, _ table: Rules.State, _ me: Int, _ file: CaseFile, _ worlds: [[UInt8]], _ random: inout SeededGenerator
    ) -> (suspect: Clue, tool: Clue, gain: Double) {
        guard worlds.count > 1 else {
            // Pergunta pelo que ainda pode ser a resposta; o iniciante às vezes esquece e pergunta qualquer coisa.
            func pick(_ clues: [Clue]) -> Clue {
                let open = clues.filter(file.canBeSolution)
                let isLost = skill.guessesAt > 1 && random.chance(1, in: 3)
                return random.element(of: open.isEmpty || isLost ? clues : open)!
            }
            let place = Clue.room(room)
            return (pick(Clue.suspects), pick(Clue.tools), file.isSolution(place) ? 0.8 : file.canBeSolution(place) ? 1 : 0.4)
        }
        var best: (suspect: Clue, tool: Clue, gain: Double) = (Clue.suspects[0], Clue.tools[0], -1)
        for suspect in Clue.suspects {
            for tool in Clue.tools {
                let gain = gain(Theory(suspect, tool, .room(room)), me, file.players, worlds) + Double(random.int(below: 1000)) * 1e-7
                if gain > best.gain { best = (suspect, tool, gain) }
            }
        }
        return best
    }

    /// Quanto a dúvida sobre a solução deve cair com a resposta a esta pergunta, em bits.
    private func gain(_ theory: Theory, _ me: Int, _ players: Int, _ worlds: [[UInt8]]) -> Double {
        let cards = theory.clues.map(\.rawValue), solution = UInt8(players)
        // Ninguém responde, ou um lugar mostra uma das três.
        var totals = Array(repeating: 0.0, count: 1 + players * 3)
        var tallies = Array(repeating: 0.0, count: totals.count * Clue.count)
        for world in worlds {
            func add(_ outcome: Int, _ weight: Double) {
                totals[outcome] += weight
                for card in 0..<Clue.count where world[card] == solution { tallies[outcome * Clue.count + card] += weight }
            }
            var isAnswered = false
            for step in 1..<players {
                let seat = (me + step) % players
                let matches = (0..<3).filter { world[cards[$0]] == UInt8(seat) }
                guard !matches.isEmpty else { continue }
                for match in matches { add(1 + seat * 3 + match, 1 / Double(matches.count)) }
                isAnswered = true
                break
            }
            if !isAnswered { add(0, 1) }
        }
        func doubt(_ outcome: Int) -> Double {
            let total = totals[outcome]
            guard total > 0 else { return 0 }
            return (0..<Clue.count).reduce(0) { sum, card in
                let share = tallies[outcome * Clue.count + card] / total
                return share > 0 ? sum - share * log2(share) : sum
            }
        }
        let after = totals.indices.reduce(0) { $0 + totals[$1] * doubt($1) } / Double(worlds.count)
        var before = 0.0
        for card in 0..<Clue.count {
            let share = totals.indices.reduce(0) { $0 + tallies[$1 * Clue.count + card] } / Double(worlds.count)
            if share > 0 { before -= share * log2(share) }
        }
        return before - after
    }

    // MARK: Andar

    private func walk(
        _ table: Rules.State, _ me: Int, _ file: CaseFile, _ worlds: [[UInt8]], _ random: inout SeededGenerator
    ) -> Rules.Move {
        let here = table.place(of: me), reach = table.destinations()
        let steps = House.steps(from: here)
        var best: (move: Rules.Move, value: Double) = (.stay, -1)
        for room in 0..<9 {
            let place = Place.room(room), isHere = place == here
            if isHere, !table.canAskHere { continue }
            var value = question(in: room, table, me, file, worlds, &random).gain + Double(random.int(below: 1000)) * 1e-6
            if isHere {
                if value > best.value { best = (.stay, value) }
            } else if reach.contains(place) {
                if value > best.value { best = (.go(place), value) }
            } else if let distance = steps[place] {
                // Cada vez a mais no caminho é uma pergunta a menos.
                value *= pow(0.5, (Double(distance - table.dice[0] - table.dice[1]) / 7).rounded(.up))
                guard value > best.value else { continue }
                let from = House.steps(from: place)
                let halls = House.size.points.map(Place.hall).filter { reach.contains($0) && from[$0] != nil }
                if let next = halls.min(by: { from[$0]! < from[$1]! }) { best = (.go(next), value) }
            }
        }
        return best.move
    }

    // MARK: Responder

    private func answer(_ table: Rules.State, _ me: Int, _ random: inout SeededGenerator) -> Clue {
        let options = table.answers(of: me)
        guard skill.hides, options.count > 1, let asker = table.inquiries.last?.asker else { return random.element(of: options)! }
        func shows(_ clue: Clue, toAsker: Bool) -> Int {
            table.inquiries.count { $0.answerer == me && $0.shown == clue && (!toAsker || $0.asker == asker) }
        }
        // Repetir não ensina nada a quem pergunta. Senão, mostra a carta que mais gente já viu.
        return options.max {
            (shows($0, toAsker: true), shows($0, toAsker: false), $0.rawValue)
                < (shows($1, toAsker: true), shows($1, toAsker: false), $1.rawValue)
        }!
    }
}
