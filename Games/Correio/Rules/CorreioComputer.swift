import Foundation
import SuiteCore

/// Como um nível joga. Todos veem o mesmo; mudam as contas e as deduções.
@_spi(Tuning) public struct CorreioSkill: Sendable {
    /// Distribuições imaginadas por decisão. Zero: joga só pela intuição.
    public var worlds = 0
    /// Chance, em cada jogada, de esquecer o que viu, o que já saiu e o que cada um não pode ter.
    public var forgets = 0.0
    /// Deduz a carta guardada pela que cada um jogou.
    public var reads = false
    /// Quanto a intuição varia.
    public var noise = 0.1

    public init() {}

    public static func of(_ level: ComputerLevel) -> CorreioSkill {
        var skill = CorreioSkill()
        switch level {
        case .iniciante:
            skill.forgets = 1
            skill.noise = 1.5
        case .casual:
            skill.forgets = 0.45
            skill.noise = 0.9
        case .intermediario: skill.noise = 0.25
        case .forte: skill.worlds = 20
        case .mestre:
            skill.worlds = 500
            skill.reads = true
        }
        return skill
    }
}

/// O adversário. Distribui as cartas que não viu de todas as formas que combinam com o que aconteceu, termina a
/// rodada em cada uma e escolhe a jogada que mais vence.
public struct CorreioComputer: ComputerPlayer {
    public typealias Rules = CorreioRules

    private let skill: CorreioSkill

    public init(level: ComputerLevel) { skill = .of(level) }
    @_spi(Tuning) public init(skill: CorreioSkill) { self.skill = skill }

    public func chooseMove(
        from observation: CorreioRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> CorreioRules.Move {
        let table = observation.table
        let moves = CorreioRules.legalMoves(in: table)
        guard moves.count > 1 else { return moves[0] }
        guard skill.worlds > 0 else { return CorreioIntuition(skill).move(in: table, &random) }

        // Chutar uma carta que não pode estar ali é sempre perder a vez.
        let unseen = CorreioIntuition.unseen(in: table, by: observation.seat)
        let useful = moves.filter {
            guard case .play(.gossip, let target?, let guess?) = $0 else { return true }
            let known = table.known[observation.seat * table.players + target]
            return known == 0 ? unseen[guess.rawValue] > 0 && table.excluded[target] & (1 << UInt16(guess.rawValue)) == 0
                : known == Int8(guess.rawValue)
        }
        let candidates = useful.isEmpty ? moves : useful
        var rates = [Double](repeating: 0, count: candidates.count)
        let mind = CorreioIntuition(CorreioSkill())
        for world in 0..<skill.worlds {
            if world % 32 == 0 { try Task.checkCancellation() }
            let start = imagine(observation, unseen, &random)
            let seed = random.next()
            for (index, move) in candidates.enumerated() {
                var state = start, luck = SeededGenerator(seed: seed)
                guard state.apply(move) else { continue }
                while state.phase == .play, state.isIn(observation.seat) {
                    guard state.apply(mind.move(in: state, &luck)) else { break }
                }
                if state.phase != .play, state.roundWinners.contains(observation.seat) { rates[index] += 1 }
            }
        }
        return candidates[rates.indices.max { rates[$0] < rates[$1] }!]
    }

    /// Reparte as cartas que não se viram, respeitando o que se sabe de cada mão.
    private func imagine(
        _ observation: CorreioRules.Observation, _ unseen: [Int], _ random: inout SeededGenerator
    ) -> CorreioRules.State {
        var state = observation.table
        let me = observation.seat, table = observation.table
        state.keepsLog = false
        state.log = []
        state.random = SeededGenerator(seed: random.next())
        var pool: [Int8] = []
        for card in 1...8 { pool += Array(repeating: Int8(card), count: unseen[card]) }
        for seat in table.hands.indices where seat != me && table.known[me * table.players + seat] != 0 {
            let card = table.known[me * table.players + seat]
            state.hands[seat] = card
            pool.remove(at: pool.firstIndex(of: card)!)
        }
        let hidden = table.hands.indices.filter { state.hands[$0] == CorreioRules.State.unknown }
        for attempt in 0..<200 {
            random.shuffle(&pool)
            var chance = 1.0
            for (index, seat) in hidden.enumerated() {
                let card = pool[pool.count - 1 - index]
                if table.excluded[seat] & (1 << UInt16(card)) != 0 { chance = 0 }
                if skill.reads, table.tell[seat] != 0 { chance *= Self.keeps[Int(table.tell[seat])][Int(card)] }
            }
            if attempt == 199 || Double(random.next() >> 11) * 0x1p-53 < chance { break }
        }
        for seat in hidden { state.hands[seat] = pool.removeLast() }
        // Com o monte vazio, a que ficou de fora pode já ter sido usada.
        state.aside = pool.removeLast()
        state.deck = pool
        return state
    }

    /// `keeps[jogada][guardada]`: chance de alguém com as duas jogar a primeira, medida em partidas simuladas. Nenhuma
    /// chega a zero, porque pessoas surpreendem.
    private static let keeps: [[Double]] = [
        [1, 1, 1, 1, 1, 1, 1, 1, 1],
        [1, 1.00, 0.52, 1.00, 0.85, 1.00, 0.97, 1.00, 1.00],
        [1, 0.63, 1.00, 0.99, 0.90, 0.93, 0.94, 1.00, 1.00],
        [1, 0.15, 0.16, 1.00, 0.35, 0.78, 0.93, 0.97, 1.00],
        [1, 0.30, 0.25, 0.80, 1.00, 0.90, 0.96, 1.00, 1.00],
        [1, 0.15, 0.22, 0.37, 0.25, 1.00, 0.92, 0.15, 0.97],
        [1, 0.18, 0.21, 0.22, 0.19, 0.23, 0.15, 0.15, 1.00],
        [1, 0.15, 0.15, 0.18, 0.15, 1.00, 1.00, 0.15, 1.00],
        [1, 0.15, 0.15, 0.15, 0.15, 0.18, 0.15, 0.15, 0.15],
    ]
}

/// Joga por uma conta rápida para cada carta. É o que os níveis mais baixos fazem, e o que os outros supõem de todos
/// ao imaginar o resto da rodada. Só usa o que o lugar da vez pode ver.
struct CorreioIntuition {
    private let skill: CorreioSkill
    init(_ skill: CorreioSkill) { self.skill = skill }

    /// Quantas cartas de cada número um lugar ainda não viu.
    static func unseen(in state: CorreioRules.State, by seat: Int) -> [Int] {
        var counts = [0, 5, 2, 2, 2, 2, 1, 1, 1, 0]
        for card in 1...8 { counts[card] -= Int(state.seen[card]) }
        counts[Int(state.hands[seat])] -= 1
        if state.turn == seat { counts[Int(state.drawn)] -= 1 }
        return counts
    }

    func move(in state: CorreioRules.State, _ random: inout SeededGenerator) -> CorreioRules.Move {
        let me = state.turn, players = state.players
        func roll() -> Double { Double(random.next() >> 11) * 0x1p-53 }
        let remembers = skill.forgets == 0 || roll() >= skill.forgets
        let unseen = remembers ? Self.unseen(in: state, by: me) : [0, 5, 2, 2, 2, 2, 1, 1, 1, 0]
        var best = CorreioRules.Move.nextRound, most = -Double.infinity
        func offer(_ score: Double, _ move: @autoclosure () -> CorreioRules.Move) {
            let score = score + roll() * skill.noise
            if score > most { (best, most) = (move(), score) }
        }
        for (card, kept) in [(state.hands[me], state.drawn), (state.drawn, state.hands[me])] {
            if kept == 7, card == 5 || card == 6 { continue }
            if card == state.drawn, card == state.hands[me], most > -.infinity { continue }
            let guest = Guest(rawValue: Int(card))!
            // Guardar a carta maior ajuda no fim da rodada.
            let base = Double(kept) * 0.05
            guard guest.needsTarget else {
                offer(card == 8 ? -9 : base + (card == 4 ? 0.3 : 0.1), .play(guest))
                continue
            }
            var hasTarget = false
            for target in 0..<players where state.isIn(target) && (target == me ? card == 5 : !state.protected[target]) {
                hasTarget = true
                if target == me {
                    offer(kept == 8 ? -9 : base - 0.1 - Double(kept) * 0.08, .play(guest, on: me))
                    continue
                }
                // O que este lugar pode ter, para quem está na vez.
                var odds = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                let result = withUnsafeMutableBytes(of: &odds) { bytes -> (Int, Double, Double, Double, Double) in
                    let odds = bytes.bindMemory(to: Double.self)
                    let known = remembers ? Int(state.known[me * players + target]) : 0
                    var total = 0.0
                    for card in 1...8 {
                        let fits = known != 0 ? card == known
                            : !remembers || state.excluded[target] & (1 << UInt16(card)) == 0
                        odds[card] = fits ? (known != 0 ? 1 : Double(unseen[card])) : 0
                        total += odds[card]
                    }
                    guard total > 0 else { return (8, 0, 0, 5, 0) }
                    var guess = 2, wins = 0.0, mean = 0.0
                    for card in 1...8 {
                        if card > 1, odds[card] > odds[guess] || (odds[card] == odds[guess] && card > guess) { guess = card }
                        wins += card < Int(kept) ? odds[card] : card > Int(kept) ? -odds[card] : 0
                        mean += Double(card) * odds[card]
                    }
                    return (guess, odds[guess] / total, wins / total, mean / total, odds[8] / total)
                }
                switch card {
                case 1: offer(base + result.1, .play(guest, on: target, guess: Guest(rawValue: result.0)))
                case 2: offer(base + (remembers && state.known[me * players + target] != 0 ? 0.05 : 0.25), .play(guest, on: target))
                case 3: offer(base + result.2, .play(guest, on: target))
                case 5: offer(base + 0.1 + result.4, .play(guest, on: target))
                default: offer(base + (result.3 - Double(kept)) * 0.12, .play(guest, on: target))
                }
            }
            if !hasTarget { offer(base, .play(guest)) }
        }
        return best
    }
}
