import SuiteCore

/// A próxima peça a acertar, com o motivo.
public struct NetHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// As técnicas que descartaram as outras posições da peça, da mais simples para a mais difícil.
        case deduction([NetTechnique])
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    public let cell: GridPoint
    /// Como a peça precisa ficar.
    public let target: NetPiece
    /// Pronta para jogar: gira a peça até `target` ou, se ela está travada, só destrava.
    public let move: NetMove
    /// Casas a destacar como justificativa.
    public let evidence: [GridPoint]
    public let explanation: String
}

extension NetRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// A posição atual das peças não prova nada, então a dica refaz o raciocínio desde o começo e aponta a
    /// primeira peça decidida que ainda não está certa. Seguir as dicas sempre leva à solução.
    public static func hint(for state: NetState) -> NetHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = NetSolver.solutions(of: state.board)
        else { return nil }

        var techniques: [GridPoint: Set<NetTechnique>] = [:]
        for step in NetSolver.deduce(state.board, upTo: .hard).steps {
            techniques[step.cell, default: []].insert(step.technique)
            guard step.remaining.count == 1, let target = step.remaining.first, state[step.cell] != target else { continue }
            let used = NetTechnique.allCases.filter(techniques[step.cell, default: []].contains)
            return hint(
                for: state, at: step.cell, target: target, reason: .deduction(used), evidence: step.evidence,
                explanation: explanation(of: used))
        }
        return state.board.size.points.first { state[$0] != solution[state.board.size.index($0)] }.map { cell in
            hint(for: state, at: cell, target: solution[state.board.size.index(cell)], reason: .revealed, evidence: [],
                 explanation: "Na solução, esta peça fica assim.")
        }
    }

    private static func hint(
        for state: NetState, at cell: GridPoint, target: NetPiece, reason: NetHint.Reason, evidence: [GridPoint],
        explanation: String
    ) -> NetHint {
        if state.isLocked(cell) {
            return NetHint(
                reason: reason, cell: cell, target: target, move: .lock([cell], false), evidence: evidence,
                explanation: "Esta peça está travada na posição errada. Destrave para poder girar.")
        }
        // De todas as voltas que servem, a menor; em empate, a horária.
        let quarters = [1, -1, 2].first { state[cell].turned($0) == target }!
        return NetHint(
            reason: reason, cell: cell, target: target, move: .turn(cell, quarters: quarters), evidence: evidence,
            explanation: explanation)
    }

    private static func explanation(of techniques: [NetTechnique]) -> String {
        let faults = techniques.map { technique in
            switch technique {
            case .sides: "não encaixa na borda ou nas vizinhas"
            case .wouldCloseLoop: "fecha um circuito"
            case .wouldIsolate: "isola um grupo de peças"
            case .refuted: "leva a um absurdo alguns passos adiante"
            }
        }
        let list = faults.count < 2
            ? faults.joined() : faults.dropLast().joined(separator: ", ") + " ou " + faults.last!
        return "Esta peça só pode ficar assim. Em qualquer outra posição, ela \(list)."
    }
}
