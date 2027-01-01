import CardCore

extension BuracoRules {
    /// Onde cartas escolhidas podem entrar na mesa.
    public enum Target: Hashable, Sendable {
        /// Um jogo novo.
        case new
        /// Um jogo já baixado do próprio lado.
        case meld(Int)
    }

    /// Um lugar que aceita as cartas e a jogada que as põe ali.
    public struct Destination: Equatable, Sendable {
        public let target: Target
        public let move: Move
    }

    /// Todos os lugares em que as cartas escolhidas podem entrar agora, só com jogadas legais. Antes de comprar,
    /// com o lixo fechado, a carta de cima vai junto. Com mais de um lugar, quem escolhe é o jogador. Quando a primeira
    /// baixada pede um mínimo, quem junta os jogos é `Draft`.
    public static func destinations(for cards: [Card], in state: State) -> [Destination] {
        let all: [Card]
        switch state.phase {
        case .over: return []
        case .play: all = cards
        case .draw:
            guard state.options.pile == .closed, let top = state.pile.last else { return [] }
            all = cards + [top]
        }
        guard !all.isEmpty else { return [] }
        let targets = [(Target.new, Play(all))] + state.melds[state.team].indices.map { (.meld($0), Play(all, onto: $0)) }
        return targets.compactMap { target, play in
            let move: Move = state.phase == .draw ? .takePile([play]) : .lay([play])
            return applying(move, to: state) == nil ? nil : Destination(target: target, move: move)
        }
    }

    /// Todas as formas de levar o lixo com poucas cartas da mão: serve para avisar que dá e para sugerir.
    public static func pileMoves(in state: State) -> [Move] {
        guard state.phase == .draw, let top = state.pile.last else { return [] }
        if state.options.pile == .open { return [.takePile([])] }
        var moves: [Move] = []
        if state.options.pileFitsMelds {
            for index in state.melds[state.team].indices { moves += pilePlays(onto: index, top: top, in: state).map { .takePile([$0]) } }
        }
        let cards = state.hands[state.turn] + [top]
        let groups = MeldFinder.newMelds(in: cards, options: state.options, using: top)
        if state.needsOpening(team: state.team) {
            moves += openings(startingWith: groups, in: state).map(Move.takePile)
        } else {
            moves += groups.map { .takePile([Play($0)]) }
        }
        return moves.filter { applying($0, to: state) != nil }
    }

    /// Como a carta de cima entra em um jogo já baixado: sozinha, ou com uma da mão se a mesa exige ou se é ela que
    /// completa o caminho (o 8 em um jogo que vai até o 6, com o 7 na mão).
    private static func pilePlays(onto index: Int, top: Card, in state: State) -> [Play] {
        let meld = state.melds[state.team][index]
        if !state.options.pileNeedsHandCard, meld.adding([top], options: state.options) != nil { return [Play([top], onto: index)] }
        var seen = Set<Int>()
        return state.hands[state.turn].compactMap { card in
            guard seen.insert(card.isJoker ? -1 : card.id % 54).inserted,
                  meld.adding([card, top], options: state.options) != nil else { return nil }
            return Play([card, top], onto: index)
        }
    }
}

extension BuracoRules {
    /// Aumentos de um jogo do lado da vez com uma carta, ou com um curinga e outra carta.
    static func extensions(of index: Int, with hand: [Card], in state: State) -> [Play] {
        let meld = state.melds[state.team][index]
        var plays: [Play] = []
        var seen = Set<Int>()
        for card in hand {
            guard seen.insert(card.isJoker ? -1 : card.id % 54).inserted else { continue }
            if meld.adding([card], options: state.options) != nil { plays.append(Play([card], onto: index)) }
        }
        guard meld.isClean, let filler = hand.first(where: { $0.rank == .two }) ?? hand.first(where: \.isJoker)
        else { return plays }
        for card in hand where card != filler && !card.isJoker && card.rank != .two {
            if !plays.contains(Play([card], onto: index)),
               meld.adding([card, filler], options: state.options) != nil {
                plays.append(Play([card, filler], onto: index))
            }
        }
        return plays
    }

    /// Jogadas legais que valem a pena considerar. Nem toda baixada possível está aqui, mas sempre há ao
    /// menos uma jogada enquanto a partida continua.
    public static func candidateMoves(in state: State) -> [Move] {
        var moves: [Move]
        switch state.phase {
        case .over: return state.isMatchOver ? [] : [.nextHand]
        case .draw: moves = [.draw] + pileMoves(in: state)
        case .play:
            moves = layMoves(in: state) + state.hands[state.turn].map(Move.discard)
        }
        return moves.filter { applying($0, to: state) != nil }
    }

    /// Baixadas a considerar na vez, ainda sem conferir se deixam a mão em condições de continuar.
    static func layMoves(in state: State) -> [Move] {
        let hand = state.hands[state.turn]
        let groups = MeldFinder.newMelds(in: hand, options: state.options)
        if state.needsOpening(team: state.team) {
            return openings(startingWith: groups, in: state).map(Move.lay)
        }
        return groups.map { .lay([Play($0)]) } + state.melds[state.team].indices.flatMap { index in
            extensions(of: index, with: hand, in: state).map { .lay([$0]) }
        }
    }

    /// Completa cada jogo com outros da mão até somar o mínimo da primeira baixada. Os jogos seguintes são procurados só
    /// nas cartas que sobram: assim cada um usa o seu curinga.
    private static func openings(startingWith firsts: [[Card]], in state: State) -> [[Play]] {
        let options = state.options
        return firsts.compactMap { first in
            // Uma busca sem saída não pode segurar o computador.
            var budget = 30
            func complete(_ groups: [[Card]], rest: [Card], points: Int) -> [[Card]]? {
                if points >= options.openingMinimum { return groups }
                guard budget > 0 else { return nil }
                budget -= 1
                let found = MeldFinder.newMelds(in: rest, options: options)
                guard points + options.points(Set(found.joined())) >= options.openingMinimum else { return nil }
                let ranked = found.map { (cards: $0, points: options.points($0)) }.sorted { $0.points > $1.points }
                for group in ranked {
                    let left = rest.filter { !group.cards.contains($0) }
                    if let all = complete(groups + [group.cards], rest: left, points: points + group.points) { return all }
                }
                return nil
            }
            let rest = state.hands[state.turn].filter { !first.contains($0) }
            return complete([first], rest: rest, points: options.points(first))?.map { Play($0) }
        }
    }
}
