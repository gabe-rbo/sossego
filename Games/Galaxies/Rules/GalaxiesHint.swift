import SuiteCore

/// O próximo passo justificado a partir das galáxias atuais.
public struct GalaxiesHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// A casa contradiz a solução e deve ser solta.
        case mistake
        case deduction(GalaxiesTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: GalaxiesMove
    /// A galáxia que recebe as casas, a destacar.
    public var galaxy: Int? { move.galaxy }
    /// Outra galáxia ou casa a destacar como justificativa.
    public var absurdity: GalaxiesDeduction.Absurdity?
    public let explanation: String
}

extension GalaxiesRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: GalaxiesState) -> GalaxiesHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = GalaxiesSolver.solutions(of: state.board)
        else { return nil }

        let size = state.board.size
        if let wrong = size.points.first(where: { cell in
            state[cell].map { $0 != solution[size.index(cell)] } ?? false
        }) {
            return GalaxiesHint(
                reason: .mistake, move: GalaxiesMove(nil, cells: [wrong]),
                explanation: "Esta casa e a do outro lado do ponto não são desta galáxia.")
        }

        let position = GalaxiesPosition(state)
        if let step = position.nextStep(upTo: .hard) {
            let deduction = GalaxiesDeduction(step, position.constraints)
            return GalaxiesHint(
                reason: .deduction(deduction.technique),
                move: GalaxiesMove(deduction.galaxy, cells: deduction.cells),
                absurdity: deduction.absurdity, explanation: explanation(of: deduction))
        }
        return size.points.first { state[$0] == nil }.map { missing in
            GalaxiesHint(
                reason: .revealed, move: GalaxiesMove(solution[size.index(missing)], cells: [missing]),
                explanation: "Na solução, esta casa é da galáxia destacada.")
        }
    }

    private static func explanation(of deduction: GalaxiesDeduction) -> String {
        switch deduction.technique {
        case .onlyReach:
            "Só a galáxia destacada alcança estas casas. As outras não têm caminho até elas, "
                + "ou não caberiam do outro lado do ponto."
        case .passage:
            "A galáxia destacada precisa ficar em um só pedaço, e todo caminho até o ponto passa por aqui."
        case .refuted:
            switch deduction.absurdity {
            case .split(let galaxy) where galaxy == deduction.galaxy:
                "Se estas casas fossem de outra galáxia, a destacada acabaria partida em dois pedaços."
            case .split:
                "Se estas casas fossem de outra galáxia, a do ponto com anel tracejado acabaria partida em dois pedaços."
            case .orphan, nil:
                "Se estas casas fossem de outra galáxia, nenhuma alcançaria a casa com borda tracejada."
            }
        }
    }
}
