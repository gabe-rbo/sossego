import Foundation
import SuiteCore

/// O próximo passo justificado a partir dos números atuais.
public struct FillingHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Um número que contradiz a solução e deve ser apagado.
        case mistake
        case deduction(FillingTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda uma casa e nunca afasta da solução.
    public let move: FillingMove
    /// As casas a destacar.
    public var evidence: [Int] = []
    /// As saídas descartadas, a marcar com ×.
    public var closedExits: [Int] = []
    /// Explicação para o jogador. "Destacada" se refere a `evidence`.
    public let explanation: String
}

extension FillingRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: FillingState) -> FillingHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = FillingSolver.uniqueSolution(of: board) else { return nil }
        let analysis = FillingAnalysis(of: state)
        let wrong = state.values.indices.filter { state.values[$0] != 0 && state.values[$0] != solution[$0] }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let cell = wrong.first(where: { analysis.status[$0]?.isWrong == true }) ?? wrong.first {
            return FillingHint(reason: .mistake, move: FillingMove(0, at: cell), explanation: "Aqui não vai \(state.values[cell]).")
        }

        let position = FillingPosition(board.size, state.values)
        guard var step = position.steps(upTo: .hard, shortest: true)?.first else {
            return solution.indices.first { state.values[$0] == 0 }.map { cell in
                FillingHint(
                    reason: .revealed, move: FillingMove(solution[cell], at: cell), explanation: "Na solução, aqui vai \(solution[cell]).")
            }
        }
        if step.technique == .onlyExit {
            // As outras casas vazias em volta só estão fora porque juntariam regiões demais. Mostra quais são.
            step.closedExits = Set(step.region.flatMap { board.neighbors[$0] })
                .filter { state.values[$0] == 0 && $0 != step.cell }.sorted()
        }
        return FillingHint(
            reason: .deduction(step.technique), move: FillingMove(step.number, at: step.cell), evidence: step.region,
            closedExits: step.closedExits, explanation: explanation(of: step))
    }

    private static func explanation(of step: FillingStep) -> String {
        let number = step.number
        switch step.technique {
        case .onlyExit:
            let reason = switch step.closedExits.count {
            case 0: ""
            case 1: " Na casa com ×, ela se juntaria a outra região e passaria de \(number)."
            default: " Nas casas com ×, ela se juntaria a outra região e passaria de \(number)."
            }
            return "A região destacada precisa de \(number) casas e só pode crescer por aqui." + reason
        case .onlyNumber where number == 1:
            return "Aqui só cabe o 1. Qualquer outro número ficaria sem espaço ou aumentaria demais uma região."
        case .onlyNumber:
            return "Aqui só cabe o \(number). Os outros números ficariam sem espaço ou aumentariam demais uma região."
        case .bottleneck:
            return "Sem esta casa, a região destacada não teria espaço para chegar a \(number)."
        case .onlySurvivor where !step.closedExits.isEmpty:
            let places = step.closedExits.count == 1 ? "pela casa com ×" : "por uma das casas com ×"
            return "A região destacada precisa crescer por aqui ou \(places). Por lá, seguindo as consequências, "
                + "uma região fica sem espaço ou grande demais. Logo, aqui vai \(number)."
        case .onlySurvivor:
            let others = step.rejected.map(String.init).formatted(.list(type: .and).locale(Locale(identifier: "pt_BR")))
            return step.rejected.count == 1
                ? "Suponha \(others) aqui. Seguindo as consequências, uma região fica sem espaço ou grande demais. Logo, aqui vai \(number)."
                : "Experimente os outros números que caberiam aqui: \(others). Com cada um, uma região acaba sem espaço ou grande demais. "
                    + "Logo, aqui vai \(number)."
        }
    }
}
