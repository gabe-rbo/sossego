import CardCore
import PoquerRules
import SuiteUI

func chips(_ count: Int) -> String { quantity(count, "ficha", "fichas") }

private extension Rank {
    /// "damas", "setes".
    var plural: String {
        switch self {
        case .ace: "ases"
        case .two: "dois"
        case .three: "três"
        case .four: "quatros"
        case .five: "cincos"
        case .six: "seis"
        case .seven: "setes"
        case .eight: "oitos"
        case .nine: "noves"
        case .ten: "dez"
        case .jack: "valetes"
        case .queen: "damas"
        case .king: "reis"
        }
    }

    var single: String {
        switch self {
        case .ace: "ás"
        case .jack: "valete"
        case .queen: "dama"
        case .king: "rei"
        default: "\(rawValue)"
        }
    }
}

extension HandRank {
    /// "Par de damas", "Sequência até o rei".
    var name: String {
        switch category {
        case .highCard: "Carta alta, \(kickers[0].single)"
        case .pair: "Par de \(ranks[0].plural)"
        case .twoPairs: "Dois pares, \(ranks[0].plural) e \(ranks[1].plural)"
        case .threeOfAKind: "Trinca de \(ranks[0].plural)"
        case .straight: "Sequência até \(upTo)"
        case .flush: "Flush, \(kickers[0].single) alto"
        case .fullHouse: "Full house, \(ranks[0].plural) com \(ranks[1].plural)"
        case .fourOfAKind: "Quadra de \(ranks[0].plural)"
        case .straightFlush: isRoyal ? "Royal flush" : "Straight flush até \(upTo)"
        }
    }

    private var upTo: String { (ranks[0] == .queen ? "a " : "o ") + ranks[0].single }

    /// Só a combinação, para caber sob as cartas.
    var shortName: String {
        switch category {
        case .highCard: "Carta alta"
        case .pair: "Par"
        case .twoPairs: "Dois pares"
        case .threeOfAKind: "Trinca"
        case .straight: "Sequência"
        case .flush: "Flush"
        case .fullHouse: "Full house"
        case .fourOfAKind: "Quadra"
        case .straightFlush: isRoyal ? "Royal flush" : "Straight flush"
        }
    }
}

@MainActor
extension PoquerRules.State {
    private static let names = ["Rosa", "Ana", "Beto", "Caio", "Duda", "Eva"]

    func name(_ seat: Int) -> String {
        seat == 0 ? "Você" : RoomNames.name(seat) ?? Self.names[(seat + viewer) % seatCount]
    }

    /// O que alguém acabou de fazer, em poucas palavras. `nil` se ainda não fez nada.
    func deed(_ seat: Int) -> String? {
        let player = players[seat]
        guard !player.cards.isEmpty else { return nil }
        if isOver { return player.won > 0 ? "+\(tally(player.won))" : player.hasFolded ? "Desistiu" : nil }
        if player.hasFolded { return "Desistiu" }
        if player.isAllIn { return "Tudo!" }
        return switch player.action {
        case .small: "Small \(tally(player.bet))"
        case .big: "Big \(tally(player.bet))"
        case .check: "Passou"
        case .call: "Pagou"
        case .bet: "Apostou"
        case .raise: "Aumentou"
        case .fold, nil: nil
        }
    }

    /// Uma frase sobre o que se espera agora ou como a mão acabou.
    var hint: String {
        if isOver { 
            // Quem leva vários potes aparece uma vez só.
            var groups: [(amount: Int, winners: [Int])] = []
            for award in awards {
                if let index = groups.firstIndex(where: { $0.winners == award.winners }) { groups[index].amount += award.amount }
                else { groups.append((award.amount, award.winners)) }
            }
            return groups.map { sentence($0.amount, $0.winners) }.joined(separator: " ")
         }
        guard turn == 0 else { return "Vez de \(name(turn))" }
        let mine = rank(0).map { $0.name + ". " } ?? ""
        return mine + (cost > 0 ? "Pagar custa \(tally(cost))." : "Ninguém apostou.")
    }

    private func sentence(_ amount: Int, _ winners: [Int]) -> String {
        let names = winners.map(name)
        let who = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " e " + names.last!
        let verb = names.count > 1 ? "dividiram" : "ganhou"
        let how = players[winners[0]].isShown ? rank(winners[0]).map { " com " + $0.name.lowercasedFirst } ?? "" : ""
        return "\(who) \(verb) \(tally(amount))\(how)."
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
