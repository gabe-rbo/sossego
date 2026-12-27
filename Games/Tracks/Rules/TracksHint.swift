import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct TracksHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(TracksTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda algum lugar e nunca afasta da solução.
    public let move: TracksMove
    /// A fileira a destacar: primeiro as linhas, depois as colunas.
    public var line: Int?
    /// As casas a destacar.
    public var evidence: [GridPoint] = []
    /// Explicação para o jogador. "Destacado" se refere a `line` e `evidence`.
    public let explanation: String
}

extension TracksRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: TracksState) -> TracksHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = TracksSolver.uniqueSolution(of: board) else { return nil }
        let crossed = Set(solution.flatMap { edge in [board.ends(of: edge).0, board.ends(of: edge).1] })
        for (place, mark) in state.marks.enumerated() where mark != .empty {
            let isEdge = place < board.edgeCount
            let isTrack = isEdge ? solution.contains(place) : crossed.contains(board.size.point(place - board.edgeCount))
            guard (mark == .track) != isTrack else { continue }
            let explanation = switch (isEdge, mark) {
            case (true, .track): "Não há trilho entre estas duas casas."
            case (true, _): "Há um trilho entre estas duas casas. A anotação está errada."
            case (false, .track): "Nenhum trilho passa por esta casa. A anotação está errada."
            case (false, _): "Um trilho passa por esta casa. A anotação está errada."
            }
            return TracksHint(reason: .mistake, move: TracksMove(.empty, at: place), explanation: explanation)
        }

        var position = TracksPosition(.init(board))
        position.apply(state.marks.indices.filter { state.marks[$0] != .empty }.map { .init(place: $0, mark: state.marks[$0]) })
        while let step = position.nextStep(upTo: .hard) {
            position.apply(step.changes)
            // Só o que muda para o jogador: um trilho já diz que a casa tem trilho, e em volta de uma casa vazia ou
            // completa não há mais o que fechar.
            let changes = step.changes.filter { isNews($0, to: state) }
            if changes.isEmpty { continue }
            var line = step.line, evidence = step.evidence
            switch step.absurdity {
            case .line(let broken): line = broken
            case .fork(let cell), .stop(let cell): evidence = [cell]
            case .loop(let cells), .clash(let cells): evidence = cells
            case nil: break
            }
            return TracksHint(
                reason: .deduction(step.technique), move: TracksMove(changes: changes), line: line,
                evidence: evidence.map(board.size.point), explanation: explanation(of: step, changes, line: line, on: board))
        }
        return solution.sorted().first { state.marks[$0] != .track }.map { edge in
            TracksHint(reason: .revealed, move: TracksMove(.track, at: edge), explanation: "Na solução, há um trilho aqui.")
        }
    }

    private static func isNews(_ change: TracksMove.Change, to state: TracksState) -> Bool {
        guard state.marks[change.place] != change.mark else { return false }
        let board = state.board
        if change.place >= board.edgeCount {
            return change.mark == .blocked || state.directions(at: board.size.point(change.place - board.edgeCount)).isEmpty
        }
        let (a, b) = board.ends(of: change.place)
        return change.mark == .track
            || [a, b].allSatisfy { state.marks[state.place(ofCell: $0)] != .blocked && state.directions(at: $0).count < 2 }
    }

    private static func explanation(
        of step: TracksStep, _ changes: [TracksMove.Change], line: Int?, on board: TracksBoard
    ) -> String {
        let isSingle = changes.count == 1
        let name = line.map { $0 < board.size.rows ? "linha" : "coluna" } ?? ""
        let number = line.map(board.clue(ofLine:)) ?? 0
        let cells = number == 1 ? "1 casa com trilho" : "\(number) casas com trilho"
        switch step.technique {
        case .cellComplete:
            // Só prepara as outras conclusões: `isNews` não deixa virar dica.
            return "O trilho da casa destacada já entra e sai. Os outros lados ficam fechados."
        case .cellNeedsBoth:
            return "O trilho da casa destacada precisa entrar e sair, e só pode ser por aqui."
        case .deadEnd:
            return "Um trilho nesta casa não teria por onde entrar e sair. Ela fica vazia."
        case .lineComplete where number == 0:
            return "O número destacado é 0. Não há trilho nesta \(name)."
        case .lineComplete:
            return "Esta \(name) já tem \(cells). O resto fica vazio."
        case .lineNeedsAll:
            return isSingle
                ? "Esta \(name) pede \(cells) e só resta uma."
                : "Esta \(name) pede \(cells) e precisa de todas as que restam."
        case .loop:
            return "Um trilho aqui fecharia um círculo com o trecho destacado."
        case .lineLastOne:
            return "Só falta uma casa com trilho nesta \(name). Duas casas vazias dela não podem se ligar, senão seriam duas."
        case .earlyArrival:
            return "Um trilho aqui ligaria a entrada à saída antes de cumprir todos os números."
        case .refuted:
            let change = step.changes[0], isEdge = change.place < board.edgeCount, isTrack = change.mark == .track
            let absurdity = switch step.absurdity {
            case .line: "a \(name) destacada não poderia ter \(cells)"
            case .fork: "a casa destacada teria mais de dois trilhos"
            case .stop: "o trilho pararia na casa destacada"
            case .loop: "o trecho destacado fecharia um círculo"
            case .clash, nil: "a casa destacada teria de ter e não ter trilho"
            }
            let place = isEdge ? "aqui" : "nesta casa"
            return "Suponha \(isTrack ? "que não há trilho" : "um trilho") \(place). Seguindo as consequências, \(absurdity). "
                + "Logo, \(isTrack ? "há um trilho" : "não há trilho") \(place)."
        }
    }
}
