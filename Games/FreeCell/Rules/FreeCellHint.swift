import CardCore
import SuiteCore
import Synchronization

extension FreeCellRules {
    /// O primeiro movimento de uma solução achada a partir daqui.
    public struct Hint: PuzzleHint, Equatable {
        public let move: Move
        public let explanation: String
        /// As cartas que se movem, para o destaque na mesa. Vazio quando não há solução conhecida.
        public let cards: [Card]
    }

    static let hintBudget = 200_000

    /// Dá as dicas e guarda o plano de onde elas saem.
    ///
    /// Uma busca nova a cada posição poderia se contradizer, mandando a carta de volta para onde estava.
    /// Seguindo o mesmo plano até o fim, pedir dica atrás de dica sempre termina o jogo.
    public final class Hints: Sendable {
        private struct Position: Hashable {
            let cells: [Card?]
            let columns: [[Card]]

            init(_ state: State) {
                cells = state.cells
                columns = state.columns
            }
        }

        /// A jogada do plano em cada posição do caminho. As fundações são o que sobra, então não entram.
        private let plan = Mutex<[Position: Move]>([:])

        public init() {}

        /// É lenta o bastante, na primeira vez, para rodar fora da thread principal.
        public func hint(for state: State) -> Hint? {
            guard !FreeCellRules.status(of: state).isFinished else { return nil }
            if let move = plan.withLock({ $0[Position(state)] }) { return makeHint(move, in: state) }

            let solution = FreeCellRules.solution(of: state, maxStates: hintBudget)
            guard let solution, let first = solution.first else {
                guard !Task.isCancelled else { return nil }
                // Uma jogada que as regras recusam: pedir de novo não mexe em nada.
                return Hint(
                    move: Move(from: .cell(0), to: .cell(0), count: 0),
                    explanation: "Não achei como terminar daqui. Tente desfazer algumas jogadas.", cards: [])
            }
            var path: [Position: Move] = [:]
            var current = state
            for move in solution {
                // Se o caminho passar duas vezes pela mesma posição, vale a jogada mais adiantada.
                path[Position(current)] = move
                guard let next = applying(move, to: current) else { break }
                current = next
            }
            plan.withLock { $0 = path }
            return makeHint(first, in: state)
        }

        private func makeHint(_ move: Move, in state: State) -> Hint {
            let cards = Array(state.cards(in: move.from).suffix(move.count))
            return Hint(move: move, explanation: describe(move, cards: cards, in: state), cards: cards)
        }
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
