import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct UndeadHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(UndeadTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: UndeadMove
    /// As pistas a destacar, com o caminho do olhar.
    public var clues: [Int] = []
    /// O total a destacar.
    public var total: UndeadMonster?
    /// Explicação para o jogador. "Destacado" se refere a `clues` e `total`.
    public let explanation: String
}

extension UndeadMonster {
    public var name: String {
        switch self {
        case .ghost: "fantasma"
        case .vampire: "vampiro"
        case .zombie: "zumbi"
        }
    }

    public var plural: String { self == .zombie ? "zumbis" : name + "s" }
}

extension UndeadRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: UndeadState) -> UndeadHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = UndeadSolver.uniqueSolution(of: board) else { return nil }
        if let cell = state.marks.indices.first(where: { board.mirrors[$0] == nil && !state.marks[$0].allows(solution[$0].monster!) }) {
            return UndeadHint(
                reason: .mistake, move: UndeadMove(.empty, at: cell),
                explanation: state.marks[cell].monster.map { "Aqui não mora um \($0.name)." } ?? "Nenhum destes dois mora aqui.")
        }

        var position = UndeadPosition(UndeadPosition.Structure(board), state.marks)
        guard let step = position.nextStep(upTo: .hard) else {
            return state.marks.indices.first { board.mirrors[$0] == nil && state.marks[$0] != solution[$0] }.map { cell in
                UndeadHint(
                    reason: .revealed, move: UndeadMove(solution[cell], at: cell), explanation: "Na solução, aqui mora um \(solution[cell].monster!.name).")
            }
        }
        var clues = step.clues, total: UndeadMonster?
        if step.technique == .totalReached || step.technique == .totalNeedsAll { total = step.monster }
        switch step.absurdity {
        case .clueTooMany(let clue), .clueTooFew(let clue): clues = [clue]
        case .totalTooMany(let monster), .totalTooFew(let monster): total = monster
        case .sightline(let line): clues = position.structure.sightlines[line].clues
        case .cell, nil: break
        }
        return UndeadHint(
            reason: .deduction(step.technique), move: UndeadMove(changes: step.changes), clues: clues, total: total,
            explanation: explanation(of: step, on: board))
    }

    private static func explanation(of step: UndeadStep, on board: UndeadBoard) -> String {
        let isSingle = step.changes.count == 1
        let number = step.clues.first.map { board.clues[$0] } ?? 0
        switch step.technique {
        case .clueFull:
            return number == 0
                ? "Do 0 destacado não se vê ninguém. Direto, só um fantasma se esconde; pelo espelho, só um vampiro."
                : "O \(number) destacado já tem todos os que pode ver. "
                    + (isSingle ? "O monstro que falta no caminho não aparece para ele." : "Os que faltam no caminho não aparecem para ele.")
        case .clueNeedsAll:
            return "Para o \(number) destacado dar certo, "
                + (isSingle ? "o monstro desta casa precisa aparecer para ele." : "os monstros de todas estas casas precisam aparecer para ele.")
                + " Direto, não pode ser fantasma; pelo espelho, não pode ser vampiro."
        case .totalReached:
            return "Todos os \(step.monster!.plural) já estão no tabuleiro. " + (isSingle ? "Aqui não mora outro." : "Nestas casas não mora nenhum.")
        case .totalNeedsAll:
            return isSingle ? "Ainda falta um \(step.monster!.name), e só esta casa pode ter." : "Só estas casas ainda podem ter os \(step.monster!.plural) que faltam."
        case .bothEnds:
            return "Junte as duas pontas deste olhar, o \(board.clues[step.clues[0]]) e o \(board.clues[step.clues[1]]). "
                + (isSingle ? "Em todas as formas de completar o caminho, sobra só isto nesta casa." : "Em todas as formas de completar o caminho, sobra só isto nestas casas.")
        case .refuted:
            let absurdity = switch step.absurdity {
            case .clueTooMany(let clue): "o \(board.clues[clue]) destacado veria monstros demais"
            case .clueTooFew(let clue): "o \(board.clues[clue]) destacado veria monstros de menos"
            case .totalTooMany(let monster): "haveria \(monster.plural) demais"
            case .totalTooFew(let monster): "faltariam lugares para os \(monster.plural)"
            case .sightline: "o olhar destacado não teria como dar certo"
            case .cell, nil: "nenhum monstro serviria em outra casa"
            }
            return "Suponha um \(step.monster!.name) aqui. Seguindo as consequências, \(absurdity). Logo, não é um \(step.monster!.name)."
        }
    }
}
