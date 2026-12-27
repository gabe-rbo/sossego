import CardCore

// Consultas para a interface. Nenhuma delas decide legalidade por conta própria.

extension FreeCellRules {
    /// Todas as jogadas legais, inclusive as inúteis.
    public static func legalMoves(in state: State) -> [Move] {
        var moves: [Move] = []
        let sources = state.cells.indices.map(Pile.cell) + (0..<columnCount).map(Pile.column)
        for source in sources {
            let available = state.cards(in: source).count
            guard available > 0 else { continue }
            for count in 1...available {
                moves += destinationPiles(in: state).map { Move(from: source, to: $0, count: count) }
                    .filter { isLegal($0, in: state) }
            }
        }
        return moves
    }

    /// Quantas cartas do topo da coluna formam uma sequência que anda junta.
    public static func runLength(inColumn index: Int, of state: State) -> Int {
        let column = state.columns[index]
        guard !column.isEmpty else { return 0 }
        var length = 1
        while length < column.count, canStack(column[column.count - length], on: column[column.count - length - 1]) {
            length += 1
        }
        return length
    }

    /// De onde sai a sequência que começa nesta carta, ou `nil` se ela não puder ser pega.
    public static func run(startingAt card: Card, in state: State) -> (source: Pile, count: Int)? {
        if let index = state.cells.firstIndex(of: card) { return (.cell(index), 1) }
        for index in 0..<columnCount {
            guard let position = state.columns[index].firstIndex(of: card) else { continue }
            let count = state.columns[index].count - position
            return count <= runLength(inColumn: index, of: state) ? (.column(index), count) : nil
        }
        return nil
    }

    /// Destinos legais da sequência que começa na carta.
    public static func destinations(forRunAt card: Card, in state: State) -> [Pile] {
        guard let (source, count) = run(startingAt: card, in: state) else { return [] }
        return destinationPiles(in: state).filter { isLegal(Move(from: source, to: $0, count: count), in: state) }
    }

    /// A jogada de um clique na carta: a fundação, uma coluna com carta, uma coluna vazia e, por último,
    /// uma célula livre.
    public static func bestMove(forRunAt card: Card, in state: State) -> Move? {
        guard let (source, count) = run(startingAt: card, in: state) else { return nil }
        let targets = destinations(forRunAt: card, in: state)
        // Mudar uma coluna inteira para outra vazia não serve para nada.
        var isWholeColumn = false
        if case let .column(index) = source { isWholeColumn = state.columns[index].count == count }
        func isEmptyColumn(_ pile: Pile) -> Bool {
            if case let .column(index) = pile { return state.columns[index].isEmpty }
            return false
        }
        let choice = targets.first { if case .foundation = $0 { true } else { false } }
            ?? targets.first { if case .column = $0 { !isEmptyColumn($0) } else { false } }
            ?? (isWholeColumn ? nil : targets.first(where: isEmptyColumn))
            ?? targets.first { if case .cell = $0 { true } else { false } }
        return choice.map { Move(from: source, to: $0, count: count) }
    }

    /// A próxima carta (a de menor valor) que pode subir sem prejudicar o jogador, ou `nil`.
    ///
    /// Uma carta de valor *r* é segura se *r* ≤ 2, ou se as duas fundações da cor oposta já chegaram a
    /// *r* − 1: assim não resta carta que precise dela como apoio.
    public static func safeAutoMove(in state: State) -> Move? {
        foundationMoves(in: state)
            .filter { isSafe($0.card, in: state) }
            .min { $0.card.rank! < $1.card.rank! }?.move
    }

    /// Quando nenhuma coluna tem carta menor embaixo de carta maior, as jogadas que terminam o jogo, em
    /// ordem. Fora disso, ou com o jogo já resolvido, um vetor vazio.
    public static func finishingMoves(in state: State) -> [Move] {
        let isSorted = state.columns.allSatisfy { column in
            zip(column, column.dropFirst()).allSatisfy { $0.rank! >= $1.rank! }
        }
        guard isSorted else { return [] }
        var current = state
        var moves: [Move] = []
        // A menor carta que falta está no topo de uma coluna ou numa célula, e cabe na fundação.
        while let next = foundationMoves(in: current).min(by: { $0.card.rank! < $1.card.rank! }),
              let after = applying(next.move, to: current) {
            moves.append(next.move)
            current = after
        }
        return status(of: current).isFinished ? moves : []
    }

    // MARK: Apoio

    static func destinationPiles(in state: State) -> [Pile] {
        Suit.allCases.map(Pile.foundation) + (0..<columnCount).map(Pile.column) + state.cells.indices.map(Pile.cell)
    }

    private static func foundationMoves(in state: State) -> [(card: Card, move: Move)] {
        let sources = state.cells.indices.map(Pile.cell) + (0..<columnCount).map(Pile.column)
        return sources.compactMap { source in
            guard let card = state.cards(in: source).last, let suit = card.suit else { return nil }
            let move = Move(from: source, to: .foundation(suit))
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
