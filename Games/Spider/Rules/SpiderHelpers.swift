import CardCore

// Consultas para a interface. Nenhuma delas decide legalidade por conta própria.

extension SpiderRules {
    /// Todas as jogadas legais, inclusive as inúteis.
    public static func legalMoves(in state: State) -> [Move] {
        var moves: [Move] = isLegal(.deal, in: state) ? [.deal] : []
        for from in 0..<columnCount {
            let length = runLength(inColumn: from, of: state)
            guard length > 0 else { continue }
            for count in 1...length {
                moves += (0..<columnCount).map { Move.move(from: from, to: $0, count: count) }
                    .filter { isLegal($0, in: state) }
            }
        }
        return moves
    }

    /// De onde sai a sequência que começa nesta carta, ou `nil` se ela não puder ser pega.
    public static func run(startingAt card: Card, in state: State) -> (column: Int, count: Int)? {
        for index in 0..<columnCount {
            guard let position = state.columns[index].faceUp.firstIndex(of: card) else { continue }
            let count = state.columns[index].faceUp.count - position
            return count <= runLength(inColumn: index, of: state) ? (index, count) : nil
        }
        return nil
    }

    /// Colunas que aceitam a sequência que começa na carta.
    public static func destinations(forRunAt card: Card, in state: State) -> [Int] {
        guard let (column, count) = run(startingAt: card, in: state) else { return [] }
        return (0..<columnCount).filter { isLegal(.move(from: column, to: $0, count: count), in: state) }
    }

    /// A jogada de um clique na carta: sobre o mesmo naipe (a sequência mais longa), sobre outro naipe e, por
    /// último, numa coluna vazia.
    public static func bestMove(forRunAt card: Card, in state: State) -> Move? {
        guard let (from, count) = run(startingAt: card, in: state) else { return nil }
        let targets = destinations(forRunAt: card, in: state)
        let sameSuit = targets.filter { state.columns[$0].faceUp.last?.suit == card.suit }
        // Mudar uma coluna inteira para outra vazia não serve para nada.
        let isWholeColumn = state.columns[from].faceDown.isEmpty && state.columns[from].faceUp.count == count
        let choice = sameSuit.max { runLength(inColumn: $0, of: state) < runLength(inColumn: $1, of: state) }
            ?? targets.first { !state.columns[$0].isEmpty }
            ?? (isWholeColumn ? nil : targets.first)
        return choice.map { .move(from: from, to: $0, count: count) }
    }
}
