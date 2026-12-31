import BuracoRules
import CardCore
import SuiteUI

/// Uma jogada pronta para ser feita, ou o motivo para mostrar ao jogador.
enum BuracoAttempt {
    case move(BuracoRules.Move)
    case refused(String)
}

/// Traduz os gestos do jogador em jogadas. Quem decide se vale é sempre `applying`; o que há aqui a mais
/// serve só para explicar uma recusa.
///
/// Tudo passa antes por `refusalOutOfTurn`: as funções das regras olham a mão de quem está na vez, que
/// não pode aparecer para o jogador.
struct BuracoActions {
    let state: BuracoRules.State

    private var hand: [Card] { state.hands[0] }

    private var refusalOutOfTurn: String? {
        state.turn == 0 && state.phase != .over ? nil : "Aguarde a sua vez."
    }

    private func attempt(_ move: BuracoRules.Move, else reason: @autoclosure () -> String) -> BuracoAttempt {
        BuracoRules.applying(move, to: state) == nil ? .refused(reason()) : .move(move)
    }

    func draw() -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .draw else { return .refused("Você já comprou nesta vez.") }
        return attempt(.draw, else: "O monte está vazio.")
    }

    func takePile(with cards: [Card], onto: Int? = nil) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .draw else { return .refused("O lixo só pode ser levado antes de comprar.") }
        guard let top = state.pile.last else { return .refused("O lixo está vazio.") }
        if state.options.pile == .open { return attempt(.takePile([]), else: "Não dá para levar o lixo agora.") }
        if cards.isEmpty, onto == nil {
            let moves = BuracoRules.pileMoves(in: state)
            switch moves.count {
            case 0:
                return .refused("Precisa usar a carta de cima (\(top.name)): selecione as cartas que vão com ela.")
            case 1:
                return .move(moves[0])
            default:
                let fitsMeld = moves.contains { if case .takePile(let plays) = $0 { plays.contains { $0.onto != nil } } else { false } }
                return .refused("Há mais de um jeito: selecione as cartas que vão com \(top.name)\(fitsMeld ? " ou clique em um jogo" : "").")
            }
        }
        if let move = BuracoRules.pileMove(with: cards, onto: onto, in: state) { return .move(move) }
        let used = cards + [top]
        let plays = onto.map { [BuracoRules.Play(used, onto: $0)] } ?? BuracoRules.plays(for: used, in: state)
        guard let plays else {
            return .refused("Essas cartas não formam jogo com a de cima do lixo (\(top.name)).")
        }
        if !state.options.pileFitsMelds, plays.first?.onto != nil {
            return .refused("Nesta mesa a carta de cima só pode abrir um jogo novo.")
        }
        return .refused(explain(plays, using: used, available: hand.count + 1, gaining: state.pile.count - 1))
    }

    /// Baixa as cartas escolhidas do jeito que der: jogo novo, aumento ou vários jogos.
    func lay(_ cards: [Card]) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .play else { return .refused("Compre ou leve o lixo antes de baixar.") }
        guard !cards.isEmpty else { return .refused("Selecione as cartas para baixar.") }
        guard let plays = BuracoRules.plays(for: cards, in: state) else {
            return .refused(invalidMeld(cards))
        }
        return attempt(.lay(plays), else: explain(plays, using: cards, available: hand.count, gaining: 0))
    }

    /// Acrescenta ao jogo `index` do próprio lado. Antes de comprar, é levar o lixo para dentro dele.
    func add(_ cards: [Card], to index: Int) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.melds[0].indices.contains(index) else { return .refused("Não há jogo com o número \(index + 1).") }
        if state.phase == .draw {
            guard state.options.pile == .closed, state.options.pileFitsMelds else {
                return .refused("Compre ou leve o lixo antes de baixar.")
            }
            return takePile(with: cards, onto: index)
        }
        guard !cards.isEmpty else { return .refused("Selecione as cartas para acrescentar a esse jogo.") }
        let plays = [BuracoRules.Play(cards, onto: index)]
        return attempt(.lay(plays), else: explain(plays, using: cards, available: hand.count, gaining: 0))
    }

    func discard(_ cards: [Card]) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .play else { return .refused("Compre ou leve o lixo antes de descartar.") }
        guard cards.count == 1, let card = cards.first else {
            return .refused("Selecione uma única carta para descartar.")
        }
        return attempt(.discard(card), else: card == state.blocked && hand.count > 1
            ? "Você acabou de levar essa carta do lixo: descarte outra."
            : "Você não pode ficar sem cartas antes de pegar o morto ou de ter \(requiredCanastra).")
    }

    private var requiredCanastra: String {
        state.options.goingOut == .clean ? "uma canastra limpa" : "uma canastra"
    }

    private func invalidMeld(_ cards: [Card]) -> String {
        let naturals = cards.filter { !$0.isJoker && $0.rank != .two }
        if cards.count >= 3, naturals.count >= 2, Set(naturals.map(\.rank)).count == 1,
           Set(naturals.map(\.suit)).count > 1 {
            return "Essa trinca não vale nesta mesa."
        }
        return cards.count < 3
            ? "Um jogo novo precisa de três cartas, e a seleção não cabe nos seus jogos."
            : "Essas cartas não formam um jogo."
    }

    /// Por que `plays` foi recusada. `available` é quanto há para baixar; `gaining`, o que ainda entra na mão.
    private func explain(_ plays: [BuracoRules.Play], using used: [Card], available: Int, gaining: Int) -> String {
        var melds = state.melds[0]
        for play in plays {
            if let index = play.onto {
                guard let meld = melds[index].adding(play.cards, options: state.options) else {
                    return "Essas cartas não cabem nesse jogo."
                }
                melds[index] = meld
            } else {
                guard let meld = Meld.arrange(play.cards, options: state.options) else {
                    return invalidMeld(play.cards)
                }
                melds.append(meld)
            }
        }
        if state.needsOpening(team: 0) {
            let points = state.options.points(used)
            if points < state.options.openingMinimum {
                return "A primeira baixada precisa somar \(tally(state.options.openingMinimum)) pontos; essa soma \(tally(points))."
            }
        }
        let remaining = available - used.count + gaining
        if remaining <= 1, !state.canTakeMorto(team: 0) {
            let hasCanastra = melds.contains { $0.allowsGoingOut(state.options) }
            if !hasCanastra {
                return "Precisa ficar com duas cartas até poder bater: falta \(requiredCanastra)."
            }
            if remaining == 0, state.options.mustDiscardToGoOut {
                return "Guarde uma carta: para bater é preciso descartar a última."
            }
        }
        return "Essa jogada não é permitida agora."
    }
}
