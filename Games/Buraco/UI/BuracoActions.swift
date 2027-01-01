import BuracoRules
import CardCore
import SuiteUI

/// Uma jogada pronta para ser feita, ou o motivo para mostrar ao jogador.
enum BuracoAttempt {
    case move(BuracoRules.Move)
    /// As cartas servem em mais de um lugar, ou falta dizer quais: o jogador escolhe na mesa. O texto, se há um, diz por quê.
    case choose(String?)
    /// Os jogos montados mudaram; ainda não é uma jogada.
    case build(BuracoRules.Draft)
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
    /// Os jogos já montados para a primeira baixada, se há algum.
    var draft: BuracoRules.Draft?

    /// A montagem em andamento ou uma vazia, se a mesa pede um mínimo agora.
    private var opening: BuracoRules.Draft? { draft ?? BuracoRules.Draft(in: state) }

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
        if draft != nil { return .refused("Leve o lixo ou cancele os jogos montados antes de comprar.") }
        return attempt(.draw, else: "O monte está vazio.")
    }

    /// Leva o lixo com `cards` da mão. Sem `target`, e com mais de um lugar possível, quem escolhe é o jogador.
    func takePile(with cards: [Card], into target: Target? = nil) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard state.phase == .draw else { return .refused("O lixo só pode ser levado antes de comprar.") }
        guard let top = state.pile.last else { return .refused("O lixo está vazio.") }
        if state.options.pile == .open { return attempt(.takePile([]), else: "Não dá para levar o lixo agora.") }
        if let opening { return build(cards, into: target, in: opening) }
        if cards.isEmpty {
            let moves = BuracoRules.pileMoves(in: state).filter { target == nil || Self.target(of: $0) == target }
            if let target {
                // Um clique no jogo que aceita a carta de cima sozinha já é a escolha. Se falta outra da mão, quem diz qual é o jogador.
                if let attempt = place([], into: target) { return attempt }
                if !moves.isEmpty {
                    return .choose("Selecione as cartas que vão com \(top.name)\(target == .new ? "" : " nesse jogo").")
                }
            } else if !moves.isEmpty {
                // Mesmo com um jeito só: sem nada escolhido, a carta nunca vai sozinha para um jogo.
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
        guard let play = play(for: used, into: target) else {
            return .refused("Essas cartas não formam jogo com a de cima do lixo (\(top.name)).")
        }
        if !state.options.pileFitsMelds, play.onto != nil {
            return .refused("Nesta mesa a carta de cima só pode abrir um jogo novo.")
        }
        if state.options.pileNeedsHandCard, cards.isEmpty, let onto = play.onto,
           state.melds[0][onto].adding([top], options: state.options) != nil {
            return .refused("A carta de cima (\(top.name)) precisa ir com outra da sua mão, no mesmo jogo.")
        }
        return .refused(explain([play], using: used, available: hand.count + 1, gaining: state.pile.count - 1))
    }

    /// Baixa as cartas escolhidas: em `target` ou, sem ele, no único lugar possível. Com mais de um, o jogador escolhe.
    /// Antes de comprar, com `takingPile`, é levar o lixo fechado com elas.
    func lay(_ cards: [Card], into target: Target? = nil, takingPile: Bool = true) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        if case .meld(let index) = target, !(draft?.melds ?? state.melds[0]).indices.contains(index) {
            return .refused("Não há jogo com o número \(index + 1).")
        }
        if state.phase == .draw, takingPile || draft != nil, state.options.pile == .closed, !state.pile.isEmpty { return takePile(with: cards, into: target) }
        guard state.phase == .play else { return .refused("Compre ou leve o lixo antes de baixar.") }
        if let opening { return build(cards, into: target, in: opening) }
        guard !cards.isEmpty else {
            return .refused(target == nil || target == .new
                ? "Selecione as cartas para baixar." : "Selecione as cartas para acrescentar a esse jogo.")
        }
        if let attempt = place(cards, into: target) { return attempt }
        guard let play = play(for: cards, into: target) else { return .refused(invalidMeld(cards, into: target)) }
        return .refused(explain([play], using: cards, available: hand.count, gaining: 0))
    }

    // MARK: Primeira baixada com mínimo

    /// Põe as cartas em um jogo montado. Um jogo que sozinho já soma o mínimo é baixado na hora; quando é preciso mais de
    /// um, nada acontece na partida até `confirm`. Sem cartas, um jogo montado volta para a mão.
    private func build(_ cards: [Card], into target: Target?, in opening: BuracoRules.Draft) -> BuracoAttempt {
        if cards.isEmpty {
            if case .meld(let index) = target, opening.melds.indices.contains(index) { return .build(opening.removing(index)) }
            if opening.needsTop, let top = opening.top {
                return opening.canUseTop
                    ? .choose(nil) : .refused("A carta de cima (\(top.name)) não forma jogo com as da sua mão.")
            }
            return target == nil && draft != nil ? confirm() : .refused("Selecione as cartas para baixar.")
        }
        let places = places(for: cards, in: opening)
        if target == nil, places.count > 1 { return .choose(nil) }
        guard let next = places.first(where: { target == nil || $0.target == target })?.next else {
            return .refused(opening.needsTop
                ? "Essas cartas não formam um jogo com a de cima do lixo (\(opening.top!.name))."
                : invalidMeld(cards, into: target))
        }
        if draft == nil, let move = next.move { return .move(move) }
        return .build(next)
    }

    /// Onde as cartas cabem entre os jogos montados, e como eles ficam.
    private func places(for cards: [Card], in opening: BuracoRules.Draft) -> [(target: Target, next: BuracoRules.Draft)] {
        let targets = [(Target.new, Int?.none)] + opening.melds.indices.map { (.meld($0), $0) }
        return targets.compactMap { target, index in opening.adding(cards, to: index).map { (target, $0) } }
    }

    /// Baixa o que foi montado e, antes de comprar, leva o lixo.
    func confirm() -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        guard let draft else { return .refused("Selecione as cartas para baixar.") }
        if let move = draft.move { return .move(move) }
        if draft.needsTop, let top = draft.top { return .refused("Falta usar a carta de cima do lixo (\(top.name)).") }
        if draft.missing > 0 {
            return .refused("Faltam \(tally(draft.missing)) pontos: a primeira baixada precisa somar \(tally(state.options.openingMinimum)).")
        }
        let takes = draft.top != nil
        return .refused(explain(draft.plays, using: draft.melds.flatMap(\.cards), available: hand.count + (takes ? 1 : 0),
                                gaining: takes ? state.pile.count - 1 : 0))
    }

    // MARK: Lugares

    /// Os lugares que recebem as cartas escolhidas agora, para realçar na mesa.
    func targets(for cards: [Card]) -> Set<Target> {
        guard refusalOutOfTurn == nil else { return [] }
        if let opening {
            if cards.isEmpty { return opening.needsTop && opening.canUseTop ? [.new] : [] }
            return Set(places(for: cards, in: opening).map(\.target))
        }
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
    private func play(for cards: [Card], into target: Target?) -> BuracoRules.Play? {
        if case .meld(let index) = target { return BuracoRules.Play(cards, onto: index) }
        if Meld.arrange(cards, options: state.options) != nil { return BuracoRules.Play(cards) }
        guard target == nil else { return nil }
        return state.melds[0].firstIndex { $0.adding(cards, options: state.options) != nil }.map { BuracoRules.Play(cards, onto: $0) }
    }

    /// Onde a jogada de levar o lixo põe a carta de cima.
    private static func target(of move: BuracoRules.Move) -> Target? {
        guard case .takePile(let plays) = move, let first = plays.first else { return nil }
        return first.onto.map(Target.meld) ?? .new
    }

    func discard(_ cards: [Card]) -> BuracoAttempt {
        if let refusal = refusalOutOfTurn { return .refused(refusal) }
        if draft != nil { return .refused("Confirme ou cancele os jogos montados primeiro.") }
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
        if cards.count >= 6 { return "Essas cartas não formam um jogo só. Baixe um jogo de cada vez." }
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
