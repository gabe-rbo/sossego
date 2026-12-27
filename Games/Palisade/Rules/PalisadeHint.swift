import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct PalisadeHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(PalisadeTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda algum traço e nunca afasta da solução.
    public let move: PalisadeMove
    /// A casa com o número a destacar.
    public var clue: GridPoint?
    /// As casas da região a destacar.
    public var area: [GridPoint] = []
    /// Explicação para o jogador. "Destacado" se refere a `clue` e `area`.
    public let explanation: String
}

extension PalisadeRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: PalisadeState) -> PalisadeHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = PalisadeSolver.uniqueSolution(of: board) else { return nil }
        for (edge, mark) in state.marks.enumerated() where mark != .empty && (mark == .fence) != solution.contains(edge) {
            return PalisadeHint(
                reason: .mistake, move: PalisadeMove(.empty, at: edge),
                explanation: mark == .fence ? "Não há cerca aqui." : "Há uma cerca aqui. A anotação está errada.")
        }

        var position = PalisadePosition(.init(board))
        for (edge, mark) in state.marks.enumerated() where mark != .empty { position.set(mark, at: edge) }
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.sorted().first { state.marks[$0] != .fence }.map { edge in
                PalisadeHint(reason: .revealed, move: PalisadeMove(.fence, at: edge), explanation: "Na solução, há uma cerca aqui.")
            }
        }
        var clue = step.clue, area = step.area
        switch step.absurdity {
        case .clue(let cell): clue = cell
        case .tooBig(let cells), .enclosed(let cells), .torn(let cells): area = cells
        case nil: break
        }
        return PalisadeHint(
            reason: .deduction(step.technique), move: PalisadeMove(changes: step.changes),
            clue: clue.map(board.size.point), area: area.map(board.size.point),
            explanation: explanation(of: step, number: clue.flatMap { board.clues[$0] } ?? 0, on: board))
    }

    private static func explanation(of step: PalisadeStep, number: Int, on board: PalisadeBoard) -> String {
        let isSingle = step.changes.count == 1, count = board.regionSize
        switch step.technique {
        case .clueNeedsAll:
            return isSingle
                ? "O \(number) destacado precisa do único traço que resta em volta dele."
                : "O \(number) destacado precisa de todos os traços que restam em volta dele."
        case .clueComplete where number == 0:
            return "Nenhuma cerca toca o 0 destacado."
        case .clueComplete:
            return "O \(number) destacado já tem todas as suas cercas. Os outros lados ficam abertos."
        case .sameRegion:
            return "As casas destacadas já estão juntas. Não há cerca entre elas."
        case .regionComplete:
            return "A região destacada já tem \(count) casas. Há cerca em volta dela toda."
        case .tooBig:
            return "Juntas, as casas destacadas passariam de \(count). Há uma cerca entre elas."
        case .alreadyApart:
            return "Já há uma cerca entre estas duas partes em outro lugar, então elas são de regiões diferentes."
        case .onlyExit:
            return "A região destacada ainda não tem \(count) casas e só pode crescer por aqui."
        case .needsRoom:
            return "Sem passar por aqui, a região destacada não alcançaria \(count) casas."
        case .clueChoices:
            return "Experimente todas as formas de cumprir o \(number) destacado sem que a região passe de \(count) casas nem fique sem espaço. "
                + (isSingle ? "Este lado sai igual em todas." : "Estes lados saem iguais em todas.")
        case .refuted:
            let isFence = step.changes[0].mark == .fence
            let absurdity = switch step.absurdity {
            case .clue: "o \(number) destacado não poderia ser cumprido"
            case .tooBig: "a região destacada passaria de \(count) casas"
            case .enclosed: "a região destacada ficaria presa com menos de \(count) casas"
            case .torn, nil: "casas da mesma região ficariam separadas por uma cerca"
            }
            return "Suponha \(isFence ? "que não há cerca" : "uma cerca") aqui. Seguindo as consequências, \(absurdity). "
                + "Logo, \(isFence ? "há uma cerca" : "não há cerca") aqui."
        }
    }
}
