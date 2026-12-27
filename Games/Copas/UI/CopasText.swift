import CardCore
import CopasRules

enum CopasNames {
    static let seats = ["Você", "À esquerda", "Em frente", "À direita"]
    /// Sujeito de uma frase.
    static let subjects = ["Você", "Quem está à esquerda", "Quem está em frente", "Quem está à direita"]
    static let turns = ["Sua vez", "Vez de quem está à esquerda", "Vez de quem está em frente", "Vez de quem está à direita"]
}

func points(_ count: Int) -> String { abs(count) == 1 ? "\(count) ponto" : "\(count) pontos" }

extension CopasRules.State {
    /// Para onde vão as cartas nesta rodada.
    var passTarget: String { ["", "à esquerda", "em frente", "à direita"][passOffset] }

    /// As cartas que o jogador recebeu, para marcar na mão enquanto a primeira vaza corre.
    var received: [Card] {
        guard phase == .play, passOffset != 0, tricks.count == 1 else { return [] }
        return passed[(4 - passOffset) % 4] ?? []
    }

    /// Uma frase sobre o que se espera agora ou o que acabou de acontecer.
    func hint(selected: Int) -> String {
        switch phase {
        case .pass:
            guard passed[0] == nil else { return "Os outros estão escolhendo o que passar." }
            let missing = 3 - selected
            return missing == 0 ? "Tudo pronto para passar \(passTarget)."
                : "Escolha \(missing == 1 ? "mais uma carta" : "\(missing) cartas") para passar \(passTarget)."
        case .over:
            guard let result = results.last else { return "" }
            if let seat = result.moonSeat {
                return "\(CopasNames.subjects[seat]) acertou a lua: levou todas as copas e a dama."
            }
            return "Você fez \(points(result.points[0])) nesta rodada."
        case .play:
            let trick = tricks.last!
            guard turn == 0 else { return "\(CopasNames.turns[turn])." }
            guard let suit = trick.plays.first?.card.suit else {
                if tricks.count == 1 { return "Sua vez: o dois de paus abre a rodada." }
                return isHeartsBroken ? "Sua vez: você abre a vaza."
                    : "Sua vez: você abre a vaza. As copas ainda não foram abertas."
            }
            return hands[0].contains { $0.suit == suit } ? "Sua vez: siga \(suit.name)."
                : "Sua vez: você não tem \(suit.name) e pode descartar."
        }
    }
}
