import CardCore

// Consultas para a interface. Nenhuma delas decide legalidade por conta própria.

extension KlondikeRules {
    /// Todas as jogadas legais, inclusive as inúteis.
    public static func legalMoves(in state: State) -> [Move] {
        var moves: [Move] = [.draw, .recycle].filter { isLegal($0, in: state) }
        let sources: [Pile] = [.waste] + Suit.allCases.map(Pile.foundation) + (0..<columnCount).map(Pile.tableau)
        for source in sources {
            let available = state.cards(in: source).count
            let counts = if case .tableau = source { available } else { min(available, 1) }
            guard counts > 0 else { continue }
            for count in 1...counts {
                moves += destinationPiles.map { Move.move(from: source, to: $0, count: count) }
                    .filter { isLegal($0, in: state) }
            }
        }
        return moves
    }

    /// De onde sai a sequência que começa nesta carta, ou `nil` se ela não puder ser pega
    /// (no monte, virada para baixo ou coberta no descarte ou na fundação).
    public static func run(startingAt card: Card, in state: State) -> (source: Pile, count: Int)? {
        for index in 0..<columnCount {
            if let position = state.tableau[index].faceUp.firstIndex(of: card) {
                return (.tableau(index), state.tableau[index].faceUp.count - position)
            }
        }
        if state.waste.last == card { return (.waste, 1) }
        if let suit = card.suit, state.foundation(suit).last == card { return (.foundation(suit), 1) }
        return nil
    }

    /// Destinos legais da sequência que começa na carta: fundação primeiro, depois colunas em ordem.
    public static func destinations(forRunAt card: Card, in state: State) -> [Pile] {
        guard let (source, count) = run(startingAt: card, in: state) else { return [] }
        return destinationPiles.filter { isLegal(.move(from: source, to: $0, count: count), in: state) }
    }

    /// A jogada de um clique na carta: a fundação, senão a coluna mais à esquerda.
    /// Nunca sugere trocar de lugar uma coluna inteira que começa em rei.
    public static func bestMove(forRunAt card: Card, in state: State) -> Move? {
        guard let (source, count) = run(startingAt: card, in: state) else { return nil }
        let destination = destinations(forRunAt: card, in: state).first { pile in
            guard case let .tableau(from) = source, case let .tableau(to) = pile else { return true }
            let column = state.tableau[from]
            return !(state.tableau[to].isEmpty && column.faceDown.isEmpty && count == column.faceUp.count)
        }
        return destination.map { .move(from: source, to: $0, count: count) }
    }

    /// A próxima carta (a de menor valor) que pode subir sem prejudicar o jogador, ou `nil`.
    ///
    /// Uma carta de valor *r* é segura se *r* ≤ 2, ou se as duas fundações da cor oposta já chegaram
    /// a *r* − 1: assim não resta carta que precise dela como apoio. Ao virar três, o descarte fica
    /// de fora, porque tirar dele muda quais cartas aparecem na próxima passagem.
    public static func safeAutoMove(in state: State) -> Move? {
        var sources = (0..<columnCount).map(Pile.tableau)
        if state.options.draw == .one { sources.append(.waste) }
        return foundationMoves(from: sources, in: state)
            .filter { isSafe($0.card, in: state) }
            .min { $0.card.rank! < $1.card.rank! }?.move
    }

    /// Com monte e descarte vazios e nenhuma carta virada para baixo, as jogadas que terminam o
    /// jogo, em ordem. Fora dessa condição (ou com o jogo já resolvido), devolve um vetor vazio.
    public static func finishingMoves(in state: State) -> [Move] {
        guard state.stock.isEmpty, state.waste.isEmpty, state.tableau.allSatisfy(\.faceDown.isEmpty)
        else { return [] }
        let columns = (0..<columnCount).map(Pile.tableau)
        var current = state
        var moves: [Move] = []
        // As colunas são decrescentes, então a menor carta restante está sempre num topo e cabe.
        while let next = foundationMoves(from: columns, in: current).min(by: { $0.card.rank! < $1.card.rank! }),
              let after = applying(next.move, to: current) {
            moves.append(next.move)
            current = after
        }
        return moves
    }

    // MARK: Apoio

    private static var destinationPiles: [Pile] {
        Suit.allCases.map(Pile.foundation) + (0..<columnCount).map(Pile.tableau)
    }

    private static func foundationMoves(from sources: [Pile], in state: State) -> [(card: Card, move: Move)] {
        sources.compactMap { source in
            guard let card = state.cards(in: source).last, let suit = card.suit else { return nil }
            let move = Move.move(from: source, to: .foundation(suit), count: 1)
            return isLegal(move, in: state) ? (card, move) : nil
        }
    }

    private static func isSafe(_ card: Card, in state: State) -> Bool {
        guard let rank = card.rank, let suit = card.suit else { return false }
        return rank <= .two || Suit.allCases
            .filter { $0.isRed != suit.isRed }
            .allSatisfy { state.foundation($0).count >= rank.rawValue - 1 }
    }
}
