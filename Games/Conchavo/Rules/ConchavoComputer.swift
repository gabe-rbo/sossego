import Foundation
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam o quanto calculam e o que deduzem.
@_spi(Tuning) public struct ConchavoSkill: Sendable {
    /// Mãos imaginadas para os outros em cada decisão. Zero: joga só pelo instinto.
    public var worlds: Int
    /// Como imagina que os outros jogam, e como joga quando não calcula.
    public var instinct = ConchavoInstinct()
    /// Dá peso às alegações ao imaginar as mãos.
    public var believes = true
    /// Ajusta-se a quem duvida demais ou de menos e a quem mente demais.
    public var adapts = true
    /// Voltas da mesa que simula antes de avaliar como ficou. Menos sorte no meio, comparação mais firme.
    public var laps = 1
    /// Diferença, em chance de ganhar, que ainda deixa a escolha em aberto.
    public var temperature = 0.012
    /// Vantagem, em chance de ganhar, que outra jogada precisa ter para deixar de lado a do instinto.
    public var habit = 0.03
    /// Chance de jogar qualquer coisa, por distração.
    public var slips = 0.0

    public init(worlds: Int) { self.worlds = worlds }

    public static func of(_ level: ComputerLevel) -> ConchavoSkill {
        var skill = ConchavoSkill(worlds: 0)
        skill.adapts = level == .mestre
        switch level {
        case .iniciante:
            // Quase não mente, não conta cartas e duvida sem critério.
            skill.instinct.bluff = 0.1
            skill.instinct.bluffBlock = 0.04
            skill.instinct.countsCards = false
            skill.instinct.trust = 1.5
            skill.instinct.temperature = 0.3
            skill.slips = 0.2
        case .casual:
            skill.instinct.bluff = 0.6
            skill.instinct.temperature = 0.13
        case .intermediario:
            skill.worlds = 12
            skill.temperature = 0.03
            skill.habit = 0.15
        case .forte:
            skill.worlds = 40
            skill.temperature = 0.03
            skill.habit = 0.05
        case .mestre: skill.worlds = 400
        }
        return skill
    }
}

/// O adversário. Imagina mãos que combinam com o que viu, termina a partida em cada uma e escolhe a jogada que mais
/// vence. Nas simulações, cada lugar decide só com a própria mão.
public struct ConchavoComputer: ComputerPlayer {
    public typealias Rules = ConchavoRules

    private let skill: ConchavoSkill

    public init(level: ComputerLevel) { skill = .of(level) }
    @_spi(Tuning) public init(skill: ConchavoSkill) { self.skill = skill }

    public func chooseMove(
        from observation: ConchavoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> ConchavoRules.Move {
        let table = observation.table, me = observation.seat
        let moves = ConchavoRules.legalMoves(in: table)
        guard moves.count > 1, let fallback = moves.first else { return moves.first ?? .pass }
        if Double(random.next() >> 11) * 0x1p-53 < skill.slips { return random.element(of: moves) ?? fallback }
        guard skill.worlds > 0 else {
            let move = skill.instinct.move(for: me, in: table, &random)
            return moves.contains(move) ? move : fallback
        }
        var rates = try winRates(of: moves, observation, &random)
        // Perto do empate, qualquer uma serve: é isso que não deixa ler as mentiras.
        let scale = 2 / Double(table.hands.indices.filter(table.isAlive).count)
        let temperature = skill.temperature * scale
        if let index = moves.firstIndex(of: skill.instinct.move(for: me, in: table, &random)) {
            rates[index] += skill.habit * scale
        }
        let best = rates.max()!
        let weights = rates.map { exp(($0 - best) / temperature) }
        var pick = Double(random.next() >> 11) * 0x1p-53 * weights.reduce(0, +)
        for (move, weight) in zip(moves, weights) {
            pick -= weight
            if pick < 0 { return move }
        }
        return moves[rates.firstIndex(of: best)!]
    }

    /// Chance de ganhar a partida com cada jogada.
    @_spi(Tuning) public func winRates(
        of moves: [ConchavoRules.Move], _ observation: ConchavoRules.Observation, _ random: inout SeededGenerator
    ) throws -> [Double] {
        let table = observation.table, me = observation.seat
        let minds = table.hands.indices.map { mind(of: $0, in: table, me: me) }
        var wins = [Double](repeating: 0, count: moves.count)
        let horizon = skill.laps * table.hands.indices.filter(table.isAlive).count
        for world in 0..<skill.worlds {
            if world % 16 == 0 { try Task.checkCancellation() }
            let start = imagine(observation, &random)
            // Os mesmos sorteios para todas as jogadas: compara melhor com menos partidas.
            let seed = random.next()
            for (index, move) in moves.enumerated() {
                var state = start
                var luck = SeededGenerator(seed: seed)
                guard state.apply(move) else { continue }
                var turns = 0
                while let seat = state.decider, state.isAlive(me), turns <= horizon {
                    let reply = minds[seat].move(for: seat, in: state, &luck)
                    if !state.apply(reply) { break }
                    if state.phase == .act { turns += 1 }
                }
                wins[index] += Self.value(of: me, in: state)
            }
        }
        return wins.map { $0 / Double(skill.worlds) }
    }

    /// Chance de um lugar vencer, pelo que cada um tem. Os pesos saíram de um ajuste a partidas simuladas.
    private static func value(of me: Int, in state: ConchavoRules.State) -> Double {
        guard state.isAlive(me) else { return 0 }
        var alive = 0
        for hand in state.hands where hand.count > 0 { alive += 1 }
        guard alive > 1 else { return 1 }
        // Com mais gente, a vantagem pesa menos: os outros vão atrás de quem lidera.
        let scale = 1 / Double(alive - 1)
        var mine = 0.0, total = 0.0
        for seat in state.hands.indices where state.isAlive(seat) {
            let hand = state.hands[seat], coins = state.coins[seat]
            var strength = (hand.count == 2 ? 1.7 : 0) + 0.23 * Double(min(coins, 8))
            if coins >= ConchavoOptions.scandalCost { strength += 0.4 }
            if hand.has(.treasurer) { strength += 1.2 }
            if hand.has(.lawyer) { strength += 0.5 }
            if hand.has(.trickster) { strength += 0.5 }
            if hand.has(.reporter) { strength += 0.4 }
            let weight = exp(strength * scale)
            total += weight
            if seat == me { mine = weight }
        }
        return mine / total
    }

    /// Como supõe que um lugar joga, pelo que ele já fez nesta partida.
    private func mind(of seat: Int, in table: ConchavoRules.State, me: Int) -> ConchavoInstinct {
        var mind = skill.instinct
        guard skill.adapts, seat != me else { return mind }
        // Quantas vezes duvidou, contra o que se espera de qualquer um.
        let usual = 0.22, patience = 6.0
        let rate = (Double(table.doubts[seat]) + usual * patience) / (Double(table.chances[seat]) + patience)
        mind.doubt += (rate - usual) * 0.9
        let lies = Double(table.caught[seat])
        mind.bluff *= 1 + 0.5 * lies
        mind.bluffBlock = min(0.8, mind.bluffBlock * (1 + 0.5 * lies))
        return mind
    }

    /// Sorteia mãos e monte com as cartas que ainda não se viram, mais vezes as que combinam com as alegações.
    private func imagine(_ observation: ConchavoRules.Observation, _ random: inout SeededGenerator) -> ConchavoRules.State {
        var state = observation.table
        let me = observation.seat
        state.keepsLog = false
        state.log = []
        state.random = SeededGenerator(seed: random.next())
        var pool: [Int8] = []
        for role in Role.allCases {
            var left = state.options.copies - state.fallenCount(role)
            for index in 0..<state.hands[me].count where state.hands[me][index] == Int8(role.rawValue) { left -= 1 }
            if state.turn == me, state.drawn == Int8(role.rawValue) { left -= 1 }
            for _ in 0..<max(0, left) { pool.append(Int8(role.rawValue)) }
        }
        let hidden = state.hands
        for attempt in 0..<24 {
            random.shuffle(&pool)
            var next = pool.count
            for seat in hidden.indices where seat != me {
                for index in 0..<hidden[seat].count {
                    next -= 1
                    state.hands[seat][index] = pool[next]
                }
            }
            if state.drawn == Hand.unknown || (state.turn != me && state.drawn >= 0) {
                next -= 1
                state.drawn = pool[next]
            }
            state.deck = Array(pool[..<next])
            guard skill.believes, attempt < 23 else { break }
            // Cada alegação que esta mão não confirma torna a mão menos provável.
            var chance = 1.0
            for seat in hidden.indices where seat != me && state.claimed[seat] != 0 {
                let trust = 1 + (skill.instinct.trust - 1) / (1 + Double(state.caught[seat]))
                for role in Role.allCases
                where state.claimed[seat] & (1 << UInt8(role.rawValue)) != 0 && !state.hands[seat].has(role) {
                    chance /= trust
                }
            }
            if Double(random.next() >> 11) * 0x1p-53 < chance { break }
        }
        return state
    }
}
