import SuiteCore

/// O próximo salto de um caminho que termina com um pino só, ou até onde voltar se não há mais nenhum.
public struct PegsHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        case way
        /// Provado: daqui não há mais saída.
        case deadEnd
        /// A busca não achou saída daqui, mas não provou que não existe.
        case lost
    }

    public let reason: Reason
    public let move: PegsMove
    public let explanation: String
}

extension PegsRules {
    public static func hint(for state: PegsState) -> PegsHint? {
        guard !status(of: state).isFinished else { return nil }
        let solver = PegsSolver(state.board), outcome = solver.solve(state.pegs)
        if case .solved(let path) = outcome { return way(path) }
        guard !Task.isCancelled, !state.trail.isEmpty else { return nil }

        // As posições por que a partida passou, da mais nova para a mais antiga. Se de uma há saída, das anteriores também há.
        var positions = [state.pegs]
        for jump in state.trail.reversed() { positions.append(positions.last! ^ jump.mask) }
        // O começo sempre tem saída.
        var bad = 0, good = positions.count - 1, isProven = outcome == .impossible
        if outcome == .unknown {
            // Um caminho achado pouco antes ainda serve se a partida o seguiu até aqui. Assim, quem segue as dicas não
            // ouve de repente que não há saída.
            for back in 1...min(4, good) {
                guard case .solved(let path) = solver.solve(positions[back]) else { continue }
                if path.starts(with: state.trail.suffix(back)) { return way(Array(path.dropFirst(back))) }
                (bad, good) = (back - 1, back)
                break
            }
            if good > 4 { bad = 4 }
        }
        // Entre a última sem saída e a primeira com saída, procura pela metade.
        while good - bad > 1 {
            guard !Task.isCancelled else { return nil }
            let middle = (good + bad) / 2
            switch solver.solve(positions[middle], PegsSolver.quick) {
            case .solved: good = middle
            case .impossible: (bad, isProven) = (middle, true)
            case .unknown: (bad, isProven) = (middle, false)
            }
        }
        guard !Task.isCancelled else { return nil }
        let count = good == 1 ? "1 salto" : "\(good) saltos"
        return PegsHint(
            reason: outcome == .impossible ? .deadEnd : .lost, move: .back(good),
            explanation: (outcome == .impossible ? "Daqui não dá mais para sobrar um só. " : "Não achei saída daqui. ")
                + (isProven ? "A última posição com saída ficou \(count) atrás." : "Sei de uma saída \(count) atrás.") + " Peça outra vez para voltar.")
    }

    private static func way(_ path: [PegsJump]) -> PegsHint {
        let rest = path.count - 1
        return PegsHint(
            reason: .way, move: .jump(from: path[0].from, to: path[0].to),
            explanation: "Salte com o pino marcado. " + (rest == 0 ? "Com este salto, sobra um só."
                : "Depois dele, ainda dá para terminar com um só, em mais \(rest) \(rest == 1 ? "salto" : "saltos")."))
    }
}
