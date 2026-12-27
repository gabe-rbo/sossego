import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct TentsHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(TentsTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: TentsMove
    /// A fileira a destacar: primeiro as linhas, depois as colunas.
    public var line: Int?
    /// As árvores ou barracas a destacar.
    public var evidence: [Int] = []
    /// Explicação para o jogador. "Destacado" se refere a `line` e `evidence`.
    public let explanation: String
}

extension TentsRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: TentsState) -> TentsHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = TentsSolver.uniqueSolution(of: board) else { return nil }
        for (cell, mark) in state.marks.enumerated() where mark != .empty && (mark == .tent) != solution.contains(cell) {
            return TentsHint(
                reason: .mistake, move: TentsMove(.empty, at: cell),
                explanation: mark == .tent ? "Não há barraca aqui." : "Há uma barraca aqui. A anotação está errada.")
        }

        var position = TentsPosition(.init(board))
        position.apply(state.marks.indices.filter { state.marks[$0] != .empty }.map { .init(cell: $0, mark: state.marks[$0]) })
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.sorted().first { state.marks[$0] != .tent }.map { cell in
                TentsHint(reason: .revealed, move: TentsMove(.tent, at: cell), explanation: "Na solução, há uma barraca aqui.")
            }
        }
        var line = step.line, evidence = step.evidence
        switch step.absurdity {
        case .line(let broken): line = broken
        case .tree(let cell), .tent(let cell), .clash(let cell): evidence = [cell]
        case .touching(let a, let b): evidence = [a, b]
        case .unpaired, nil: break
        }
        return TentsHint(
            reason: .deduction(step.technique), move: TentsMove(changes: step.changes), line: line, evidence: evidence,
            explanation: explanation(of: step, line: line, on: board))
    }

    private static func explanation(of step: TentsStep, line: Int?, on board: TentsBoard) -> String {
        let isSingle = step.changes.count == 1
        let name = line.map { $0 < board.size.rows ? "linha" : "coluna" } ?? ""
        let number = line.map(board.clue(ofLine:)) ?? 0
        let tents = number == 1 ? "1 barraca" : "\(number) barracas"
        switch step.technique {
        case .farFromTrees:
            return isSingle
                ? "Esta casa não tem árvore ao lado, então não pode ter barraca."
                : "Estas casas não têm árvore ao lado, então não podem ter barraca."
        case .lineComplete where number == 0:
            return "O número destacado é 0. Não há barraca nesta \(name)."
        case .lineComplete:
            return "Esta \(name) já tem \(tents). O resto fica vazio."
        case .lineNeedsAll:
            return isSingle
                ? "Esta \(name) pede \(tents) e só resta uma casa."
                : "Esta \(name) pede \(tents) e precisa de todas as casas que restam."
        case .besideTent:
            return "Barracas não se tocam, nem pelas pontas. Em volta da barraca destacada não há outra."
        case .treesServed:
            return step.evidence.count == 1
                ? "A árvore destacada já tem a sua barraca, e esta casa não tem outra árvore ao lado."
                : "As árvores ao lado desta casa já têm as suas barracas."
        case .onlyPlace:
            return "A árvore destacada só tem este lugar para a barraca."
        case .lineChoices:
            return "Experimente todas as formas de pôr \(tents) nesta \(name) sem que se toquem. "
                + (isSingle ? "Esta casa sai igual em todas." : "Estas casas saem iguais em todas.")
        case .treeChoices:
            return "Onde quer que fique a barraca da árvore destacada, ela encosta "
                + (isSingle ? "nesta casa." : "nestas casas.")
        case .refuted:
            let isTent = step.changes[0].mark == .tent
            let absurdity = switch step.absurdity {
            case .line: "a \(name) destacada não poderia ter \(tents)"
            case .tree: "a árvore destacada ficaria sem barraca"
            case .tent: "a barraca na casa destacada ficaria sem árvore"
            case .touching: "haveria barracas coladas nas casas destacadas"
            case .clash: "a casa destacada teria de ter e não ter uma barraca"
            case .unpaired, nil: "não daria para ter uma barraca para cada árvore"
            }
            return "Suponha \(isTent ? "que não há barraca" : "uma barraca") aqui. Seguindo as consequências, \(absurdity). "
                + "Logo, \(isTent ? "há uma barraca" : "não há barraca") aqui."
        }
    }
}
