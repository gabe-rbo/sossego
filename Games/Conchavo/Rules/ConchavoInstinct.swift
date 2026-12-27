import Foundation
import SuiteCore

/// Um jeito de jogar sem calcular: diz a verdade quase sempre, mente às vezes e duvida pelas contas.
///
/// É como jogam os níveis mais baixos, e é o que os mais altos supõem dos outros ao simular o resto da partida.
/// Só usa a mão do próprio lugar e o que está à vista de todos.
@_spi(Tuning) public struct ConchavoInstinct: Sendable {
    /// Peso de uma mentira ao escolher a ação; a verdade pesa perto de 3.
    public var bluff = 0.35
    /// Chance de barrar sem ter o papel.
    public var bluffBlock = 0.22
    /// Quanto uma alegação antiga ou nova aumenta a chance de a pessoa ter mesmo o papel.
    public var trust = 3.0
    /// Somado ao limite em que vale a pena duvidar: positivo duvida mais.
    public var doubt = 0.0
    /// Quanto conta derrubar um aliado do outro quando a jogada não é comigo; o resto fica para os demais.
    public var share = 0.6
    /// Quão imprevisível é perto do limite.
    public var temperature = 0.06
    /// Conta as cartas à vista.
    public var countsCards = true

    public init() {}

    /// Quanto vale ter cada papel, para escolher o que perder e o que guardar.
    static let worth: [Double] = [1.0, 0.95, 0.65, 0.85, 0.6]

    // MARK: Contas

    /// Chance de um lugar ter um papel, para quem está em `observer`.
    func chance(of role: Role, at seat: Int, for observer: Int, in state: ConchavoRules.State) -> Double {
        let cards = state.hands[seat].count
        guard cards > 0 else { return 0 }
        var copies = state.options.copies, hidden = state.options.copies * Role.allCases.count
        if countsCards {
            let mine = state.hands[observer]
            hidden -= mine.count
            for role in Role.allCases { hidden -= state.fallenCount(role) }
            copies -= state.fallenCount(role)
            for index in 0..<mine.count where mine[index] == Int8(role.rawValue) { copies -= 1 }
        }
        guard copies > 0 else { return 0 }
        var without = Double(hidden - copies) / Double(hidden)
        if cards == 2 { without *= Double(hidden - copies - 1) / Double(hidden - 1) }
        guard state.claimed[seat] & (1 << UInt8(role.rawValue)) != 0 else { return 1 - without }
        // Quem alega mais papéis do que tem cartas merece menos crédito.
        let extra = max(0, state.claimed[seat].nonzeroBitCount - cards)
        let odds = (1 - without) / max(1e-9, without) * (1 + (trust - 1) / Double(1 + extra))
        return odds / (1 + odds)
    }

    private func roll(_ random: inout SeededGenerator) -> Double { Double(random.next() >> 11) * 0x1p-53 }

    private func decide(_ value: Double, over limit: Double, _ random: inout SeededGenerator) -> Bool {
        roll(&random) < 1 / (1 + exp((limit - value) / temperature))
    }

    // MARK: Decisões

    func move(for seat: Int, in state: ConchavoRules.State, _ random: inout SeededGenerator) -> ConchavoRules.Move {
        switch state.phase {
        case .act: act(seat, state, &random)
        case .challengeAction, .challengeBlock: doubts(seat, state, &random) ? .challenge : .pass
        case .block: blocks(seat, state, &random) ? .block : .pass
        case .lose: .lose(leastUseful(state.hands[seat], fallen: state))
        case .fortune: .keep(swap(state.hands[seat], drawn: state.drawn))
        case .over: .pass
        }
    }

    private func act(_ seat: Int, _ state: ConchavoRules.State, _ random: inout SeededGenerator) -> ConchavoRules.Move {
        let coins = state.coins[seat], hand = state.hands[seat]
        // O adversário mais perigoso, com alguma variação.
        var rival = -1, most = -Double.infinity
        var purse = -1, mostCoins = -Double.infinity
        for other in state.hands.indices where other != seat && state.isAlive(other) {
            let noise = roll(&random)
            let danger = 1.6 * Double(state.hands[other].count) + 0.35 * Double(state.coins[other]) + noise
            if danger > most { (rival, most) = (other, danger) }
            let taken = Double(min(2, state.coins[other])) * 2 + noise
                - 3 * chance(of: .seer, at: other, for: seat, in: state)
            if state.coins[other] > 0, taken > mostCoins { (purse, mostCoins) = (other, taken) }
        }
        if coins >= ConchavoOptions.scandalCost, state.mustCauseScandal || roll(&random) < 0.93 {
            return .act(.scandal, on: rival)
        }
        /// Com o papel, o peso cheio; sem ele, o da mentira, que cai quando muita gente já viu as cartas dele.
        func weight(_ role: Role, _ honest: Double) -> Double {
            if hand.has(role) { return honest }
            guard state.fallenCount(role) < state.options.copies else { return 0 }
            let rarity = 1 - Double(state.fallenCount(role)) / Double(state.options.copies)
            return bluff * honest / 3 * rarity * (hand.count == 1 ? 0.75 : 1)
        }
        let weights: [(Double, ConchavoRules.Move)] = [
            (0.35, .act(.work)),
            (0.75, .act(.potluck)),
            (weight(.treasurer, 3), .act(.tax, on: rival)),
            (coins >= ConchavoOptions.denounceCost ? weight(.reporter, 5) : 0, .act(.denounce, on: rival)),
            (purse >= 0 && state.coins[purse] > 1 ? weight(.trickster, 2.4) : 0, .act(.swindle, on: purse)),
            (weight(.seer, 1.4), .act(.fortune)),
        ]
        var pick = roll(&random) * weights.reduce(0) { $0 + $1.0 }
        for (weight, move) in weights where weight > 0 {
            pick -= weight
            if pick < 0 { return move }
        }
        return .act(.work)
    }

    private func doubts(_ seat: Int, _ state: ConchavoRules.State, _ random: inout SeededGenerator) -> Bool {
        guard let (other, role) = state.doubted else { return false }
        let honest = chance(of: role, at: other, for: seat, in: state)
        if honest == 0 { return true }
        let left = state.hands.reduce(0) { $0 + ($1.count > 0 ? 1 : 0) }
        // Derrubar um aliado do outro ajuda todos; perder um é só meu prejuízo.
        var gain = share / Double(left - 1)
        let isMine = state.phase == .challengeAction ? state.target == seat : state.turn == seat
        if isMine {
            gain += state.action == .denounce ? 0.8 : 0.3
            if state.phase == .challengeAction, state.action == .denounce, state.hands[seat].count == 1 {
                // Vai perder tudo se não fizer nada: duvida, a não ser que dizer ter um advogado pareça melhor.
                if state.hands[seat].has(.lawyer) { return false }
                return decide(1 - honest, over: 0.5 - doubt, &random)
            }
        }
        let loss = state.hands[seat].count == 1 ? 1.5 : 1.0
        let limit = gain / (gain + loss) + doubt
        return decide(limit, over: honest, &random)
    }

    private func blocks(_ seat: Int, _ state: ConchavoRules.State, _ random: inout SeededGenerator) -> Bool {
        let role = state.action.blocker!, hand = state.hands[seat]
        if state.fallenCount(role) >= state.options.copies { return false }
        if hand.has(role) { return roll(&random) < (state.action == .potluck ? 0.75 : 0.95) }
        switch state.action {
        case .denounce: return hand.count == 1 || roll(&random) < bluffBlock * 1.6
        case .swindle: return roll(&random) < bluffBlock
        default: return roll(&random) < bluffBlock * 0.4
        }
    }

    /// Repetir um papel vale pouco.
    private static func value(_ a: Int8, _ b: Int8) -> Double {
        a == b ? worth[Int(a)] * 1.25 : worth[Int(a)] + worth[Int(b)]
    }

    private func leastUseful(_ hand: Hand, fallen state: ConchavoRules.State) -> Int {
        Self.worth[Int(hand[0])] <= Self.worth[Int(hand[1])] ? 0 : 1
    }

    private func swap(_ hand: Hand, drawn: Int8) -> Int? {
        guard hand.count == 2 else { return Self.worth[Int(drawn)] > Self.worth[Int(hand[0])] ? 0 : nil }
        let keep = Self.value(hand[0], hand[1])
        let (first, second) = (Self.value(drawn, hand[1]), Self.value(hand[0], drawn))
        if max(first, second) <= keep { return nil }
        return first >= second ? 0 : 1
    }
}
