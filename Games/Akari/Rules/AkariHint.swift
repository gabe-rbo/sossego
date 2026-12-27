import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct AkariHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// A marca contradiz a solução e deve ser apagada.
        case mistake
        case deduction(AkariTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: AkariMove
    /// A pista ou casa a destacar como justificativa.
    public let evidence: GridPoint?
    /// Explicação para o jogador. "Destacada" se refere a `evidence`.
    public let explanation: String
}

extension AkariRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: AkariState) -> AkariHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = AkariSolver.solutions(of: state.board)
        else { return nil }

        let lamps = Set(solution)
        let points = state.board.size.points
        if let wrong = points.first(where: { state[$0] == .lamp && !lamps.contains($0) }) {
            return AkariHint(
                reason: .mistake, move: AkariMove(.empty, at: [wrong]), evidence: nil,
                explanation: "Esta lâmpada não pode ficar aqui.")
        }
        if let wrong = points.first(where: { state[$0] == .cross && lamps.contains($0) }) {
            return AkariHint(
                reason: .mistake, move: AkariMove(.empty, at: [wrong]), evidence: nil,
                explanation: "Esta casa não deveria estar marcada com ×.")
        }

        if let step = AkariPosition(state)?.nextStep(upTo: .hard) {
            let deduction = AkariDeduction(step, size: state.board.size)
            let mark: AkariMark = deduction.lamps.isEmpty ? .cross : .lamp
            return AkariHint(
                reason: .deduction(deduction.technique),
                move: AkariMove(mark, at: deduction.lamps + deduction.crosses),
                evidence: deduction.evidence,
                explanation: explanation(of: deduction, on: state.board))
        }
        return solution.first { state[$0] != .lamp }.map { missing in
            AkariHint(
                reason: .revealed, move: AkariMove(.lamp, at: [missing]), evidence: nil,
                explanation: "Na solução, há uma lâmpada nesta casa.")
        }
    }

    private static func explanation(of deduction: AkariDeduction, on board: AkariBoard) -> String {
        let clue: Int? = if case .black(let clue) = board[deduction.evidence] { clue } else { nil }
        let number = clue.map { "o \($0) destacado" }
        let atStart = clue.map { "O \($0) destacado" }
        let lampHere = deduction.crosses.count == 1
            ? "Uma lâmpada aqui" : "Uma lâmpada em qualquer uma destas casas"
        switch deduction.technique {
        case .clueComplete where clue == 0:
            return "O 0 destacado não aceita nenhuma lâmpada ao lado."
        case .clueComplete:
            return "\(atStart!) já tem todas as suas lâmpadas. Não cabe mais nenhuma ao lado dele."
        case .clueNeedsAll:
            return deduction.lamps.count == 1
                ? "\(atStart!) precisa da única casa livre que resta ao lado dele."
                : "\(atStart!) precisa de todas as casas livres que restam ao lado dele."
        case .onlyLightSource:
            return deduction.lamps == [deduction.evidence]
                ? "Nenhuma outra casa consegue iluminar esta. A lâmpada precisa ficar nela mesma."
                : "Só uma lâmpada aqui consegue iluminar a casa destacada."
        case .wouldBlockLight:
            return "\(lampHere) deixaria a casa destacada sem nenhum lugar de onde receber luz."
        case .wouldStarveClue:
            return "\(lampHere) deixaria \(number!) sem casas livres suficientes."
        case .lampRefuted, .crossRefuted:
            let assumption = deduction.technique == .lampRefuted
                ? "Suponha uma lâmpada aqui" : "Suponha que não haja lâmpada aqui"
            let absurdity = number.map { "\($0) não poderia ser cumprido" } ?? "a casa destacada ficaria sem luz"
            return "\(assumption). Seguindo as consequências, \(absurdity). Logo, vale o contrário."
        }
    }
}
