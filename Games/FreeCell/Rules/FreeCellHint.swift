import CardCore
import SuiteCore

extension FreeCellRules {
    /// O primeiro movimento de uma solução achada a partir daqui.
    public struct Hint: PuzzleHint, Equatable {
        public let move: Move
        public let explanation: String
        /// As cartas que se movem, para o destaque na mesa. Vazio quando não há solução conhecida.
        public let cards: [Card]
    }

    static let hintBudget = 200_000

    /// Procura uma solução a partir da posição. É lenta o bastante para rodar fora da thread principal.
    public static func hint(for state: State) -> Hint? {
        guard !status(of: state).isFinished else { return nil }
        if let move = solution(of: state, maxStates: hintBudget)?.first {
            let cards = Array(state.cards(in: move.from).suffix(move.count))
            return Hint(move: move, explanation: describe(move, cards: cards, in: state), cards: cards)
        }
        guard !Task.isCancelled else { return nil }
        // Uma jogada que as regras recusam: pedir de novo não mexe em nada.
        return Hint(
            move: Move(from: .cell(0), to: .cell(0), count: 0),
            explanation: "Não achei como terminar daqui. Tente desfazer algumas jogadas.", cards: [])
    }

    private static func describe(_ move: Move, cards: [Card], in state: State) -> String {
        guard let lead = cards.first else { return "" }
        let more = cards.count == 1 ? "" : cards.count == 2 ? " e a carta em cima" : " e as \(cards.count - 1) em cima"
        func article(_ card: Card) -> String { card.rank == .queen ? "a" : "o" }
        let what = "\(article(lead)) \(lead.name)" + more
        switch move.to {
        case .foundation: return "Guarde \(what) na fundação."
        case .cell: return "Guarde \(what) numa célula livre."
        case let .column(index):
            guard let top = state.columns[index].last else { return "Leve \(what) para a coluna vazia." }
            return "Leve \(what) para cima d\(article(top)) \(top.name)."
        }
    }

    // MARK: Ponte com o solucionador

    /// A solução em jogadas das regras, ou `nil` se o solucionador não achou nenhuma dentro do limite.
    static func solution(of state: State, maxStates: Int) -> [Move]? {
        func code(_ card: Card) -> UInt8 { UInt8(card.suit!.rawValue * 13 + card.rank!.rawValue - 1) }
        let steps = FreeCellSolver.solve(
            columns: state.columns.map { $0.map(code) },
            cells: state.cells.map { $0.map(code) ?? FreeCellSolver.noCard },
            cellCount: state.cells.count,
            foundations: state.foundations.map(\.count),
            maxStates: maxStates)
        func pile(_ number: Int) -> Pile {
            if number < FreeCellSolver.firstCell { return .column(number) }
            if number < FreeCellSolver.firstFoundation { return .cell(number - FreeCellSolver.firstCell) }
            return .foundation(Suit(rawValue: number - FreeCellSolver.firstFoundation)!)
        }
        return steps?.map { Move(from: pile(Int($0.from)), to: pile(Int($0.to)), count: Int($0.count)) }
    }
}
