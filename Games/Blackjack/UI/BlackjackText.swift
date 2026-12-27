import BlackjackRules
import SuiteUI

func chips(_ count: Int) -> String { quantity(count, "ficha", "fichas") }

extension HandValue {
    /// "17", ou "7/17" quando um ás ainda pode valer 1.
    var text: String { isSoft && total < 21 ? "\(hard)/\(total)" : "\(total)" }
}

@MainActor
extension BlackjackRules.State {
    private static let names = ["Rosa", "Ana", "Beto", "Caio", "Duda"]

    func name(_ seat: Int) -> String {
        seat == 0 ? "Você" : RoomNames.name(seat) ?? Self.names[(seat + viewer) % seatCount]
    }

    /// Uma frase sobre o que se espera agora ou o que acabou de acontecer.
    var hint: String {
        switch phase {
        case .bet:
            guard turn == 0 else { return "Vez de \(name(turn)) apostar" }
            return isFreshShoe && roundNumber > 1 ? "Cartas embaralhadas. Quanto você aposta?" : "Quanto você aposta?"
        case .insurance:
            guard turn == 0 else { return "\(name(turn)) decide sobre o seguro" }
            return "A banca mostra um ás. Quer seguro contra o blackjack?"
        case .play:
            guard turn == 0, let hand else { return "Vez de \(name(turn))" }
            let which = players[0].hands.count > 1 ? "\(handIndex + 1)ª mão: " : "Você tem "
            return "\(which)\(hand.value.text). A banca mostra \(dealer[0].points == 1 ? "um ás" : "\(dealer[0].points)")."
        case .over: return summary
        }
    }

    private var summary: String {
        let bank = HandValue(dealer)
        let dealer = dealer.isNatural ? "Blackjack da banca" : bank.isBust ? "A banca estourou com \(bank.total)"
            : self.dealer.count < 2 ? "" : "A banca fez \(bank.total)"
        let mine = players[0]
        guard !mine.hands.isEmpty else { return dealer + "." }
        // O seguro explica por que um empate pode custar fichas.
        let insurance = mine.insurance > 0 ? ", com o seguro" : ""
        let net = mine.net > 0 ? "você ganhou \(tally(mine.net))" : mine.net < 0 ? "você perdeu \(tally(-mine.net))" : "você não ganhou nem perdeu"
        let own = mine.hands.count == 1 ? mine.hands[0].outcome : nil
        let start = own == .blackjack ? "Blackjack" : own == .bust ? "Você estourou" : own == .surrender ? "Você desistiu" : dealer
        return start.isEmpty ? net.prefix(1).uppercased() + net.dropFirst() + insurance + "." : "\(start): \(net)\(insurance)."
    }
}
