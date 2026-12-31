import BuracoRules
import CardCore
import SuiteUI

/// Como chamar cada lugar e cada lado. O jogador humano é sempre o lugar 0.
@MainActor
struct BuracoNames {
    let table: BuracoOptions.Table

    init(_ options: BuracoOptions) { table = options.table }

    func seat(_ seat: Int) -> String {
        if seat == 0 { return "Você" }
        if let name = RoomNames.name(seat) { return name }
        if table == .duel { return "Adversário" }
        return ["Você", "À esquerda", "Parceiro", "À direita"][seat]
    }

    /// "Vez do parceiro", para o título e o aviso de quem joga.
    func turn(of seat: Int) -> String {
        if seat == 0 { return "Sua vez" }
        if let name = RoomNames.name(seat) { return "Vez de \(name)" }
        if table == .duel { return "Vez do adversário" }
        return ["Sua vez", "Vez de quem está à esquerda", "Vez do parceiro", "Vez de quem está à direita"][seat]
    }

    nonisolated static func cards(_ count: Int) -> String { count == 1 ? "1 carta" : "\(count) cartas" }

    func team(_ team: Int) -> String {
        if table == .duel { return team == 0 ? "Você" : RoomNames.opponent ?? "Adversário" }
        return team == 0 ? "Nós" : "Eles"
    }

    func melds(of team: Int) -> String {
        if table == .duel { return team == 0 ? "Seus jogos" : RoomNames.opponent.map { "Jogos de \($0)" } ?? "Jogos do adversário" }
        return team == 0 ? "Nossos jogos" : "Jogos deles"
    }
}

extension BuracoRules.State {
    /// O que o lugar fez na última vez dele (ou está fazendo), ou `nil` se ainda não jogou.
    func turnSummary(of seat: Int) -> String? {
        // Antes de comprar, o registro ainda é o da vez anterior.
        if turn == seat, phase == .draw { return nil }
        let record = turns[seat]
        var parts: [String] = []
        if record.takenFromPile > 0 {
            parts.append("Levou o lixo (\(record.takenFromPile))")
        } else if record.discard != nil || record.laid > 0 || record.tookMorto || (turn == seat && phase == .play) {
            // Um registro vazio é igual ao de quem ainda não jogou.
            parts.append("Comprou")
        }
        if record.laid > 0 { parts.append("Baixou \(tally(record.laid))") }
        if record.tookMorto { parts.append("Pegou o morto") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension Meld {
    /// A etiqueta de uma canastra, com o símbolo que a distingue sem depender da cor.
    func badge(_ options: BuracoOptions) -> (text: String, symbol: String)? {
        guard isCanastra else { return nil }
        guard isClean else { return ("Suja", "drop.fill") }
        let points = bonus(options)
        if points == options.cleanPoints { return ("Limpa", "checkmark") }
        return ("\(points)", points >= 1000 ? "crown.fill" : "star.fill")
    }

    /// O curinga e a carta que ele substitui: "2 = 8♥". Em uma trinca, só o valor.
    var wildLabel: String? {
        guard let wild, let stands = wildStandsFor else { return nil }
        return "\(wild.isJoker ? "★" : "2") = \(stands.rank.symbol)\(stands.suit?.sign ?? "")"
    }

    /// As etiquetas sobre as cartas, de cima para baixo. `isStacked` é falso quando só cabe uma.
    func labels(isStacked: Bool, options: BuracoOptions = .closed) -> [(text: String, symbol: String?)] {
        guard let badge = badge(options) else { return wildLabel.map { [($0, nil)] } ?? [] }
        guard let wildLabel else { return [("\(badge.text) · \(cards.count)", badge.symbol)] }
        return isStacked
            ? [(wildLabel, nil), ("\(badge.text) · \(cards.count)", badge.symbol)]
            : [("\(cards.count) · \(wildLabel)", badge.symbol)]
    }

    /// "Sequência de copas, 3 a 9".
    var title: String {
        switch kind {
        case .sequence(let suit):
            func symbol(_ position: Int) -> String { Rank(rawValue: position == 14 ? 1 : position)!.symbol }
            return "Sequência de \(suit.name), \(symbol(low)) a \(symbol(low + cards.count - 1))"
        case .set(let rank): return "Trinca de \(rank.symbol)"
        }
    }

    /// "dois de paus no lugar do oito de copas".
    var wildSentence: String? {
        guard let wild, let stands = wildStandsFor else { return nil }
        let place = stands.suit.map { "\(stands.rank.name) de \($0.name)" } ?? stands.rank.name
        let name = wild.isJoker ? "curinga do baralho" : wild.name
        return "\(name) no lugar d\(stands.rank == .queen ? "a" : "o") \(place)"
    }

    /// Descrição falada: "sequência de copas, de três a nove, canastra limpa".
    func spokenDescription(_ options: BuracoOptions) -> String {
        var text: String
        switch kind {
        case .sequence(let suit):
            func name(_ position: Int) -> String { Rank(rawValue: position == 14 ? 1 : position)!.name }
            text = "sequência de \(suit.name), de \(name(low)) a \(name(low + cards.count - 1))"
        case .set(let rank):
            text = "trinca de \(rank.name)"
        }
        text += ", \(BuracoNames.cards(cards.count))"
        if let wildSentence { text += ", com \(wildSentence)" }
        if let badge = badge(options) { text += ", canastra \(isClean && badge.text != "Limpa" ? "de " : "")\(badge.text.lowercased())" }
        return text
    }
}

extension Suit {
    /// O naipe em um texto corrido, sem virar emoji.
    var sign: String { ["♣", "♦", "♥", "♠"][rawValue] + "\u{FE0E}" }
}

extension [Card] {
    /// Junta os valores iguais, o que ajuda a ver trincas.
    func sortedByRank() -> [Card] {
        sorted { a, b in
            (a.isJoker ? 1 : 0, a.rank?.rawValue ?? 0, a.suit?.rawValue ?? 0, a.id)
                < (b.isJoker ? 1 : 0, b.rank?.rawValue ?? 0, b.suit?.rawValue ?? 0, b.id)
        }
    }
}
