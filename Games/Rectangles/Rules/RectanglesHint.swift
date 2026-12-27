import SuiteCore

/// O próximo passo justificado: um retângulo a pôr ou um a tirar.
public struct RectanglesHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Um retângulo não é da solução.
        case mistake
        case deduction(RectanglesTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    public let move: RectanglesMove
    public let piece: RectanglesPiece
    /// A casa que justifica, se houver.
    public var cell: GridPoint?
    /// As outras posições, já descartadas.
    public var rejected: [RectanglesPiece] = []
    public let explanation: String
}

extension RectanglesRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: RectanglesState) -> RectanglesHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = RectanglesSolver.uniqueSolution(of: board) else { return nil }
        if let index = state.pieces.firstIndex(where: { !solution.contains($0) }) {
            let piece = state.pieces[index]
            let explanation = switch RectanglesAnalysis(of: state).pieces[index] {
            case .noNumber: "Este retângulo não tem número."
            case .manyNumbers: "Este retângulo tem mais de um número."
            case .wrongArea: "Este retângulo tem \(piece.area) casas, e o número dele pede \(board.numbers(in: piece)[0])."
            case .right: "Este retângulo não leva à solução."
            }
            return RectanglesHint(reason: .mistake, move: .remove(piece), piece: piece, explanation: explanation)
        }

        var position = RectanglesPosition(board)
        for piece in state.pieces { position.place(piece) }
        guard let step = position.steps(upTo: .hard, shortest: true)?.first else {
            return board.size.points.lazy.compactMap { cell in solution.first { $0.contains(cell) } }
                .first { !state.pieces.contains($0) }.map { piece in
                    RectanglesHint(reason: .revealed, move: .place(piece), piece: piece, explanation: "Este retângulo é da solução.")
                }
        }
        return RectanglesHint(
            reason: .deduction(step.technique), move: .place(step.piece), piece: step.piece, cell: step.cell,
            rejected: step.rejected, explanation: explanation(of: step))
    }

    private static func explanation(of step: RectanglesStep) -> String {
        let number = step.piece.area
        return switch step.technique {
        case .onlyShape:
            "O retângulo do \(number) só cabe nesta posição."
        case .onlyCover:
            "Só este retângulo, o do \(number), alcança a casa destacada."
        case .claimed:
            "Algumas casas já têm dono: as que um número cobre em qualquer posição e as que só um número alcança. "
                + "Sem invadir as dos outros nem largar as suas, o \(number) só cabe aqui."
        case .onlySurvivor:
            "Experimente cada posição do \(number), nos tracejados: sobraria uma casa sem dono ou um número sem espaço. "
                + "Só esta posição resiste."
        }
    }
}
