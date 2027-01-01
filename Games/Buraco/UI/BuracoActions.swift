import BuracoRules
import CardCore
import SuiteUI

/// Uma jogada pronta para ser feita, ou o motivo para mostrar ao jogador.
enum BuracoAttempt {
    case move(BuracoRules.Move)
    /// As cartas servem em mais de um lugar, ou falta dizer quais: o jogador escolhe na mesa. O texto, se há um, diz por quê.
    case choose(String?)
    case refused(String)
}

/// Traduz os gestos do jogador em jogadas. Quem decide se vale é sempre `applying`; o que há aqui a mais
/// serve só para explicar uma recusa.
///
/// Tudo passa antes por `refusalOutOfTurn`: as funções das regras olham a mão de quem está na vez, que
/// não pode aparecer para o jogador.
struct BuracoActions {
    typealias Target = BuracoRules.Target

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

    /// Leva o lixo com `cards` da mão. Sem `target`, e com mais de um lugar possível, quem escolhe é o jogador.
    func takePile(with cards: [Card], into target: Target? = nil) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .draw else { return .refused("O lixo só pode ser levado antes de comprar.") }
        guard let top = state.pile.last else { return .refused("O lixo está vazio.") }
        if state.options.pile == .open { return attempt(.takePile([]), else: "Não dá para levar o lixo agora.") }
        if cards.isEmpty {
            let moves = BuracoRules.pileMoves(in: state).filter { target == nil || Self.target(of: $0) == target }
            if let target {
                if moves.count == 1 { return .move(moves[0]) }
                if moves.count > 1 {
                    return .choose("Há mais de um jeito: selecione as cartas que vão com \(top.name)\(target == .new ? "" : " nesse jogo").")
                }
            } else if !moves.isEmpty {
                // Com um lugar só e nenhuma carta da mão, não há o que escolher.
                if moves.count == 1, case .takePile(let plays) = moves[0], plays.flatMap(\.cards) == [top] { return .move(moves[0]) }
                return .choose(nil)
            } else {
                return .refused(state.options.pileNeedsHandCard
                    ? "A carta de cima (\(top.name)) precisa ir com outra da sua mão, no mesmo jogo."
                    : "Precisa usar a carta de cima (\(top.name)): selecione as cartas que vão com ela.")
            }
        } else if let attempt = place(cards, into: target) {
            return attempt
        }
        let used = cards + [top]
        guard let plays = plays(for: used, into: target) else {
            return .refused("Essas cartas não formam jogo com a de cima do lixo (\(top.name)).")
        }
        if !state.options.pileFitsMelds, plays.first?.onto != nil {
            return .refused("Nesta mesa a carta de cima só pode abrir um jogo novo.")
        }
        if state.options.pileNeedsHandCard, cards.isEmpty, let onto = plays.first?.onto,
           state.melds[0][onto].adding([top], options: state.options) != nil {
            return .refused("A carta de cima (\(top.name)) precisa ir com outra da sua mão, no mesmo jogo.")
        }
        return .refused(explain(plays, using: used, available: hand.count + 1, gaining: state.pile.count - 1))
    }

    /// Baixa as cartas escolhidas: em `target` ou, sem ele, no único lugar possível. Com mais de um, o jogador escolhe.
    /// Antes de comprar, com `takingPile`, é levar o lixo fechado com elas.
    func lay(_ cards: [Card], into target: Target? = nil, takingPile: Bool = true) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        if case .meld(let index) = target, !state.melds[0].indices.contains(index) {
            return .refused("Não há jogo com o número \(index + 1).")
        }
        if state.phase == .draw, takingPile, state.options.pile == .closed, !state.pile.isEmpty { return takePile(with: cards, into: target) }
        guard state.phase == .play else { return .refused("Compre ou leve o lixo antes de baixar.") }
        guard !cards.isEmpty else {
            return .refused(target == nil || target == .new
                ? "Selecione as cartas para baixar." : "Selecione as cartas para acrescentar a esse jogo.")
        }
        if let attempt = place(cards, into: target) { return attempt }
        guard let plays = plays(for: cards, into: target) else { return .refused(invalidMeld(cards, into: target)) }
        return .refused(explain(plays, using: cards, available: hand.count, gaining: 0))
    }

    /// Os lugares que recebem as cartas escolhidas agora, para realçar na mesa.
    func targets(for cards: [Card]) -> Set<Target> {
        guard refusalOutOfTurn == nil else { return [] }
        if cards.isEmpty, state.phase == .draw { return Set(BuracoRules.pileMoves(in: state).compactMap(Self.target)) }
        return Set(BuracoRules.destinations(for: cards, in: state).map(\.target))
    }

    /// Se a carta de cima do lixo entra em algum jogo sem nenhuma da mão.
    var topGoesAlone: Bool { refusalOutOfTurn == nil && state.phase == .draw && !BuracoRules.destinations(for: [], in: state).isEmpty }

    /// A jogada para `target`, ou o pedido de escolha; `nil` se as cartas não entram.
    private func place(_ cards: [Card], into target: Target?) -> BuracoAttempt? {
        let all = BuracoRules.destinations(for: cards, in: state)
        if let target { return all.first { $0.target == target }.map { .move($0.move) } }
        return all.count > 1 ? .choose(nil) : all.first.map { .move($0.move) }
    }

    /// A jogada que se tentou, para explicar por que ela não vale.
    private func plays(for cards: [Card], into target: Target?) -> [BuracoRules.Play]? {
        switch target {
        case nil: BuracoRules.plays(for: cards, in: state)
        case .new: BuracoRules.newMelds(for: cards, in: state)
        case .meld(let index): [BuracoRules.Play(cards, onto: index)]
        }
    }

    /// Onde a jogada de levar o lixo põe a carta de cima.
    private static func target(of move: BuracoRules.Move) -> Target? {
        guard case .takePile(let plays) = move, let first = plays.first else { return nil }
        return first.onto.map(Target.meld) ?? .new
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

    private func invalidMeld(_ cards: [Card], into target: Target? = nil) -> String {
        let naturals = cards.filter { !$0.isJoker && $0.rank != .two }
        if cards.count >= 3, naturals.count >= 2, Set(naturals.map(\.rank)).count == 1,
           Set(naturals.map(\.suit)).count > 1 {
            return "Essa trinca não vale nesta mesa."
        }
        if cards.count >= 3 { return "Essas cartas não formam um jogo\(target == .new ? " novo" : "")." }
        return target == .new
            ? "Um jogo novo precisa de três cartas."
            : "Um jogo novo precisa de três cartas, e a seleção não cabe nos seus jogos."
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
