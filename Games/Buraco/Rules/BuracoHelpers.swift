import CardCore

extension BuracoRules {
    /// Como baixar exatamente as cartas escolhidas: um jogo novo, o aumento de um jogo da mesa ou vários
    /// jogos novos de uma vez. Não confere se a jogada inteira é legal; isso é de `applying`.
    public static func plays(for cards: [Card], in state: State) -> [Play]? {
        guard !cards.isEmpty else { return nil }
        if Meld.arrange(cards, options: state.options) != nil { return [Play(cards)] }
        let melds = state.melds[state.team]
        if let index = melds.firstIndex(where: { $0.adding(cards, options: state.options) != nil }) {
            return [Play(cards, onto: index)]
        }
        return partition(cards, options: state.options).map { $0.map { Play($0) } }
    }

    /// Divide as cartas em jogos válidos sem sobrar nenhuma. Limitado a 14 cartas, o que basta para uma mão.
    static func partition(_ cards: [Card], options: BuracoOptions) -> [[Card]]? {
        guard (6...14).contains(cards.count) else { return nil }
        var failed = Set<Int>()
        func pick(_ mask: Int) -> [Card] { cards.indices.filter { mask >> $0 & 1 == 1 }.map { cards[$0] } }
        func solve(_ rest: Int) -> [[Card]]? {
            if rest == 0 { return [] }
            if rest.nonzeroBitCount < 3 || failed.contains(rest) { return nil }
            let first = rest & -rest
            let others = rest ^ first
            // Todos os subconjuntos que contêm a primeira carta, dos maiores para os menores.
            var subset = others
            while true {
                let group = subset | first
                if group.nonzeroBitCount >= 3, Meld.arrange(pick(group), options: options) != nil,
                   let tail = solve(rest ^ group) { return [pick(group)] + tail }
                if subset == 0 { break }
                subset = (subset - 1) & others
            }
            failed.insert(rest)
            return nil
        }
        return solve((1 << cards.count) - 1)
    }

    /// A jogada de levar o lixo com as cartas escolhidas na mão, ou `nil` se elas não a justificam.
    /// `onto` força um jogo da mesa; sem ele, procura o melhor uso.
    public static func pileMove(with cards: [Card], onto: Int? = nil, in state: State) -> Move? {
        guard state.phase == .draw, let top = state.pile.last else { return nil }
        func legal(_ move: Move) -> Move? { applying(move, to: state) == nil ? nil : move }
        if state.options.pile == .open { return legal(.takePile([])) }
        let all = cards + [top]
        if let onto { return legal(.takePile([Play(all, onto: onto)])) }
        if Meld.arrange(all, options: state.options) != nil, let move = legal(.takePile([Play(all)])) { return move }
        for index in state.melds[state.team].indices {
            if let move = legal(.takePile([Play(all, onto: index)])) { return move }
        }
        guard var groups = partition(all, options: state.options),
              let first = groups.firstIndex(where: { $0.contains(top) }) else { return nil }
        groups.swapAt(0, first)
        return legal(.takePile(groups.map { Play($0) }))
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
            let others = MeldFinder.newMelds(in: state.hands[state.turn], options: state.options)
            moves += openings(startingWith: groups, others: others, in: state).map(Move.takePile)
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
            return openings(startingWith: groups, others: groups, in: state).map(Move.lay)
        }
        return groups.map { .lay([Play($0)]) } + state.melds[state.team].indices.flatMap { index in
            extensions(of: index, with: hand, in: state).map { .lay([$0]) }
        }
    }

    /// Junta jogos sem cartas em comum até somar o mínimo da primeira baixada.
    private static func openings(startingWith firsts: [[Card]], others: [[Card]], in state: State) -> [[Play]] {
        let ranked = others.map { (cards: $0, points: state.options.points($0)) }.sorted { $0.points > $1.points }
        return firsts.compactMap { first in
            var plays = [Play(first)], used = Set(first), points = state.options.points(first)
            for group in ranked where points < state.options.openingMinimum && used.isDisjoint(with: group.cards) {
                plays.append(Play(group.cards))
                used.formUnion(group.cards)
                points += group.points
            }
            return points >= state.options.openingMinimum ? plays : nil
        }
    }
}
