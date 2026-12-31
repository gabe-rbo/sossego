import CardCore
import CachetaRules
import SuiteUI

/// Como chamar cada lugar. A mesa gira no sentido do relógio; contra um só, ele fica em frente.
@MainActor
struct CachetaNames {
    let players: Int

    /// 1 à esquerda, 2 em frente e 3 à direita.
    nonisolated static func side(_ seat: Int, players: Int) -> Int {
        switch (players, seat) {
        case (2, 1): 2
        case (3, 2): 3
        default: seat
        }
    }

    private func pick(_ seat: Int, _ names: [String]) -> String { names[Self.side(seat, players: players)] }

    func seat(_ seat: Int) -> String {
        if seat != 0, let name = RoomNames.name(seat) { return name }
        return players == 2 && seat == 1 ? "Adversário" : pick(seat, ["Você", "À esquerda", "Em frente", "À direita"])
    }
    func subject(_ seat: Int) -> String {
        if seat != 0, let name = RoomNames.name(seat) { return name }
        return players == 2 && seat == 1 ? "O adversário"
            : pick(seat, ["Você", "Quem está à esquerda", "Quem está em frente", "Quem está à direita"])
    }
    func turn(_ seat: Int) -> String {
        if seat != 0, let name = RoomNames.name(seat) { return "Vez de \(name)" }
        return players == 2 && seat == 1 ? "Vez do adversário"
            : pick(seat, ["Sua vez", "Vez de quem está à esquerda", "Vez de quem está em frente", "Vez de quem está à direita"])
    }
}

extension String {
    /// "Quem está à esquerda" no meio de uma frase. Nome de pessoa não muda.
    @MainActor var lowercasedFirst: String {
        hasPrefix("Quem ") || hasPrefix("O adv") ? prefix(1).lowercased() + dropFirst() : self
    }
}

func points(_ count: Int) -> String { quantity(count, "ponto", "pontos") }

/// Como a mão aparece. Só muda a ordem na tela.
enum HandOrder: String, CaseIterable {
    case suit, rank, melds

    var name: String {
        switch self {
        case .suit: "Por naipe"
        case .rank: "Por valor"
        case .melds: "Jogos prontos primeiro"
        }
    }
}

@MainActor
extension CachetaRules.State {
    var names: CachetaNames { CachetaNames(players: seatCount) }

    /// A carta que o jogador acabou de comprar ou pegar.
    var drawn: Card? { phase == .discard && turn == 0 ? hands[0].last : nil }

    nonisolated func hand(in order: HandOrder) -> [Card] {
        switch order {
        case .suit: return hands[0].sortedForHand()
        case .rank:
            // Os coringas impressos ficam no fim.
            func key(_ card: Card) -> (Int, Int, Int) { (card.rank?.rawValue ?? 14, card.suit?.rawValue ?? 4, card.id) }
            return hands[0].sorted { key($0) < key($1) }
        case .melds:
            let ready = readyMelds(for: 0).flatMap { $0 }
            return ready + hands[0].filter { !ready.contains($0) }.sortedForHand()
        }
    }

    /// Uma frase sobre o que se espera agora ou o que acabou de acontecer.
    func hint(selected: Card?) -> String {
        let seat = CachetaRules.seatToMove(in: self)?.index
        switch phase {
        case .over:
            guard let result, let winner = result.winner else { return "O monte acabou e ninguém bateu: ninguém perde ponto." }
            guard result.win != nil else {
                return winner == 0 ? "Todos os outros correram: a rodada é sua." : "Só \(names.subject(winner).lowercasedFirst) ficou na rodada."
            }
            let how = result.win?.usesTen == true ? " com dez cartas" : ""
            let losers = hands.indices.filter { $0 != winner && !hands[$0].isEmpty && !ran[$0] }
            let who = losers.count == 1 ? names.subject(losers[0]) : "Cada um dos outros"
            // Em uma sala, a partida segue depois que a pessoa sai.
            if winner != 0, hands[0].isEmpty || ran[0] { return "\(names.subject(winner)) bateu\(how)." }
            return winner == 0 ? "Você bateu\(how)! \(who) perde \(points(result.cost))."
                : "\(names.subject(winner)) bateu\(how). Você perde \(points(result.cost))."
        case .decide:
            guard seat == 0 else { return "\(names.subject(seat ?? 0)) decide se fica." }
            return "Correr custa 1 ponto. Se ficar e outro bater, você perde \(options.tenCardsCostTwo ? "2 ou 3" : "2")."
        case .claim:
            return seat == 0 ? "Você bate com \(pile.last!.rank == .queen ? "a" : "o") \(pile.last!.name), que acabou de cair." : "\(names.subject(seat ?? 0)) quer a carta."
        case .draw:
            if ran[0] { return "Você correu. \(names.turn(turn))." }
            guard turn == 0 else { return "\(names.turn(turn))." }
            return pile.isEmpty ? "Sua vez: compre do monte." : "Sua vez: compre do monte ou pegue a carta do lixo."
        case .discard:
            if ran[0] { return "Você correu. \(names.turn(turn))." }
            guard turn == 0 else { return "\(names.turn(turn))." }
            if win(for: 0) != nil { return "Você pode bater!" }
            if let selected { return "Descartar \(selected.name)? Clique de novo para confirmar." }
            return "Escolha uma carta para descartar."
        }
    }
}
