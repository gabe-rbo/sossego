import CardCore
import MauMauRules
import SuiteUI

@MainActor
extension MauMauRules.State {
    private static let names = ["Rosa", "Ana", "Beto", "Caio", "Duda", "Eva"]

    func name(_ seat: Int) -> String {
        seat == 0 ? "Você" : RoomNames.name(seat) ?? Self.names[(seat + viewer) % seatCount]
    }

    /// O que acabou de acontecer, para quem não estava olhando.
    var news: String? {
        let parts = events.compactMap { event in
            switch event {
            case .played(let seat, _, let suit): suit.map { "\(name(seat)) pediu \($0.name)" }
            case .drew(let seat, let count): count == 0 ? nil : "\(name(seat)) comprou \(count)"
            case .passed(let seat): "\(name(seat)) passou"
            case .skipped(let seat): seat == 0 ? "Você perdeu a vez" : "\(name(seat)) perdeu a vez"
            case .reversed: aliveCount == 2 ? nil : "O sentido mudou"
            case .forgot(let seat, let count): "\(name(seat)) esqueceu de avisar e comprou \(count)"
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Uma frase sobre o que se espera agora.
    func hint(choosingSuit: Bool) -> String {
        if phase == .over, let result {
            let who = result.winner == 0 ? "Você bateu!" : "\(name(result.winner)) bateu."
            // Em uma sala, a partida segue depois que a pessoa sai.
            guard options.length != .oneRound, result.winner != 0, result.costs[0] > 0 else { return who }
            return "\(who) Você perde \(quantity(result.costs[0], "ponto", "pontos"))."
        }
        guard turn == 0 else { return "Vez de \(name(turn))" }
        if choosingSuit { return "Que naipe o próximo tem de seguir?" }
        let plays = MauMauRules.playable(in: self)
        if pending > 0 {
            return plays.isEmpty ? "Você tem de comprar \(pending)."
                : "Compre \(pending) ou responda com \(options.usesJokers ? "um 7 ou curinga" : "outro 7")."
        }
        if hasDrawn, options.draw == .one { return "A carta comprada serve: jogue ou fique com ela." }
        if plays.isEmpty { return drawable > 0 ? "Nada serve: compre uma carta." : "Não há o que jogar nem comprar." }
        let ranks = top.rank.flatMap { $0 == .jack ? nil : $0.symbol }.map { [$0] } ?? []
        let jacks = top.rank != .jack || options.jackOnJack ? ["valete"] : []
        let choices = [suit.name] + ranks + jacks + (options.usesJokers ? ["curinga"] : [])
        guard choices.count > 1 else { return "Sua vez: \(choices[0])." }
        return "Sua vez: \(choices.dropLast().joined(separator: ", ")) ou \(choices.last!)."
    }
}
