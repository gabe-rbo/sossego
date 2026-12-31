import CardCore
import SuiteUI
import TrucoRules

/// Como chamar cada lugar e cada lado. O jogador humano é sempre o lugar 0 e a mesa gira para a direita
/// dele, como no jogo de verdade.
@MainActor
struct TrucoNames {
    let table: TrucoOptions.Table

    init(_ options: TrucoOptions) { table = options.table }

    func seat(_ seat: Int) -> String {
        if seat == 0 { return "Você" }
        if let name = RoomNames.name(seat) { return name }
        if table == .duel { return "Adversário" }
        return ["Você", "À direita", "Parceiro", "À esquerda"][seat]
    }

    func turn(of seat: Int) -> String {
        if seat == 0 { return "Sua vez" }
        if let name = RoomNames.name(seat) { return "Vez de \(name)" }
        if table == .duel { return "Vez do adversário" }
        return ["Sua vez", "Vez de quem está à direita", "Vez do parceiro", "Vez de quem está à esquerda"][seat]
    }

    /// "O adversário", "Quem está à direita": sujeito de uma frase.
    func subject(_ seat: Int) -> String {
        if seat == 0 { return "Você" }
        if let name = RoomNames.name(seat) { return name }
        if table == .duel { return "O adversário" }
        return ["Você", "Quem está à direita", "Seu parceiro", "Quem está à esquerda"][seat]
    }

    func team(_ team: Int) -> String {
        if table == .duel { return team == 0 ? "Você" : RoomNames.opponent ?? "Adversário" }
        return team == 0 ? "Nós" : "Eles"
    }

    /// "Vocês ganharam", "Eles ganharam".
    func won(_ team: Int) -> String {
        if table == .duel { return team == 0 ? "Você ganhou" : "\(RoomNames.opponent ?? "O adversário") ganhou" }
        return team == 0 ? "Vocês ganharam" : "Eles ganharam"
    }
}

extension TrucoOptions {
    /// Como se pede cada degrau. Na escada 2, 4, 8, 10 e 12 o "seis" vale oito: é o nome do pedido.
    func call(_ step: Int) -> String {
        switch step {
        case 1: "Truco"
        case 2: "Seis"
        case 3: ladder == .mineira ? "Dez" : ladder == .tentos ? "Doze" : "Nove"
        default: "Doze"
        }
    }

    /// Mão de dez ou de onze.
    var specialName: String { specialScore == 10 ? "Mão de dez" : "Mão de onze" }

    /// O apelido da manilha, ou `nil` para as outras cartas.
    func nickname(_ card: Card, vira: Card?) -> String? {
        if card.isJoker { return "Três e meio" }
        guard isManilha(card, vira: vira) else { return nil }
        return switch card.suit! {
        case .clubs: "Zap"
        case .hearts: "Copeta"
        case .spades: "Espadilha"
        case .diamonds: "Pica-fumo"
        }
    }
}

func points(_ count: Int) -> String { count == 1 ? "1 ponto" : "\(count) pontos" }

@MainActor
extension TrucoRules.State {
    /// O que o lugar acabou de dizer, enquanto a vaza é a mesma.
    func speech(of seat: Int) -> String? {
        guard let call = calls.last(where: { $0.seat == seat }), call.trick == tricks.count - 1 else { return nil }
        return switch call.kind {
        case .raise: "\(options.call(call.step))!"
        case .accept: call.step == 0 ? "Vamos jogar" : "Aceito"
        case .run: "Corro"
        }
    }

    /// Uma frase sobre o que acabou de acontecer ou o que se espera agora.
    func hint(canAct: Bool) -> String {
        let names = TrucoNames(options)
        let seat = TrucoRules.seatToMove(in: self)?.index
        switch phase {
        case .over:
            guard let result else { return "" }
            guard let team = result.team else { return "As três vazas empataram: ninguém pontua." }
            let reason = result.byRunning ? " porque o outro lado correu" : ""
            let game = isGameOver && !isMatchOver ? " e a partida" : ""
            return "\(names.won(team)) \(points(result.points))\(game)\(reason)."
        case .special:
            guard seat == 0 else { return "\(options.specialName): o outro lado decide se joga." }
            let stake = options.ladder.values[1]
            return "\(options.specialName): jogar vale \(stake); correr dá \(options.ladder.values[0]) ao outro lado."
        case .answer:
            let call = calls.last!
            let text = "\(names.subject(call.seat)) pediu \(options.call(call.step).lowercased())"
            return seat == 0 ? "\(text): a mão passa a valer \(pendingStake!)." : "\(text). Esperando a resposta."
        case .play:
            guard seat == 0 else { return "\(names.turn(of: turn))." }
            if isPlayedBlind { return "Mão de ferro: jogue sem ver as cartas." }
            return tricks.last!.plays.isEmpty ? "Sua vez: você abre a vaza." : "Sua vez: jogue uma carta."
        }
    }
}
