import SuiteCore

/// A próxima casa que se pode abrir, ou marcar, e o porquê.
public struct MineHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma bandeira está em uma casa que se prova segura.
        case wrongFlag
        case deduction(MineStep.Technique)
        /// As técnicas não bastam. Nunca acontece em campos criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    public let move: MineMove
    /// Os números que justificam, para destacar.
    public let evidence: [Int]
    public let explanation: String

    public var target: Int {
        switch move {
        case .open(let i), .flag(let i), .chord(let i): i
        }
    }
}

extension CampoMinadoRules {
    /// Parte só dos números à mostra: as bandeiras do jogador não contam como certeza e as minas escondidas
    /// não são consultadas.
    public static func hint(for state: MineState) -> MineHint? {
        guard status(of: state) == .playing else { return nil }
        var knowledge = MineKnowledge(state.view)
        while let step = knowledge.nextStep(upTo: .hard) {
            if let i = step.safe.first(where: { state.flags[$0] }) {
                return MineHint(
                    reason: .wrongFlag, move: .flag(i), evidence: step.evidence,
                    explanation: "Esta bandeira está errada. " + explain(step, isMine: false, in: state.view))
            }
            if let i = step.safe.first {
                return MineHint(
                    reason: .deduction(step.technique), move: .open(i), evidence: step.evidence,
                    explanation: explain(step, isMine: false, in: state.view))
            }
            if let i = step.mines.first(where: { !state.flags[$0] }) {
                return MineHint(
                    reason: .deduction(step.technique), move: .flag(i), evidence: step.evidence,
                    explanation: explain(step, isMine: true, in: state.view))
            }
            // Estas minas já têm bandeira: ficam sabidas e o raciocínio segue.
            knowledge.markMines(step.mines)
        }
        return state.opened.indices.first { !state.opened[$0] && !state.mines[$0] && !state.flags[$0] }.map {
            MineHint(reason: .revealed, move: .open($0), evidence: [], explanation: "Esta casa não tem mina.")
        }
    }

    private static func explain(_ step: MineStep, isMine: Bool, in view: MineView) -> String {
        let number = step.evidence.first.flatMap { view.numbers[$0] }
        let conclusion = isMine ? "há uma mina aqui" : "esta casa é segura"
        switch step.technique {
        case .count:
            return isMine
                ? "O \(number!) destacado precisa de todas as casas que restam em volta: \(conclusion)."
                : "O \(number!) destacado já tem todas as suas minas: \(conclusion)."
        case .total:
            return isMine
                ? "Restam tantas minas quanto casas sem resposta: \(conclusion)."
                : "Todas as minas já foram localizadas: \(conclusion)."
        case .pair:
            return "Comparando os dois números destacados, \(conclusion)."
        case .pairWithTotal:
            return "Juntando o número destacado com o total de minas, \(conclusion)."
        case .supposition:
            let assumption = isMine ? "Se não houvesse mina aqui" : "Se houvesse uma mina aqui"
            let absurdity = number.map { "o \($0) destacado ficaria impossível" } ?? "o total de minas não fecharia"
            return "\(assumption), \(absurdity). Logo, \(conclusion)."
        }
    }
}
