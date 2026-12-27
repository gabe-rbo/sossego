import SuiteCore

/// A próxima cor de um caminho que cabe nas jogadas que restam, ou até onde voltar se não há nenhum conhecido.
public struct FloodHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        case way
        /// Provado: as jogadas que restam não bastam.
        case tooLate
        /// A busca não achou um caminho que caiba, mas não provou que não existe.
        case lost
    }

    public let reason: Reason
    public let move: FloodMove
    public let explanation: String
}

extension FloodRules {
    /// `name` diz ao jogador qual é a cor, com o artigo.
    public static func hint(for state: FloodState, name: (Int) -> String) -> FloodHint? {
        guard !status(of: state).isFinished else { return nil }
        // Da posição de agora até o começo. Um caminho achado mais atrás também serve se a partida o seguiu até aqui.
        // Assim, quem segue as dicas desde o começo nunca fica sem a próxima.
        var target: Int?
        for count in (0...state.trail.count).reversed() {
            let position = state.position(after: count)
            guard let path = FloodSolver(position).solve(within: position.movesLeft) else {
                if Task.isCancelled { return nil }
                continue
            }
            let played = state.trail[count...]
            if played.elementsEqual(path.prefix(played.count)) {
                let color = path[played.count], rest = path.count - played.count - 1
                let ending = rest == 0 ? "A grade fica com uma cor só." : "Depois, dá para terminar em mais \(rest) \(rest == 1 ? "jogada" : "jogadas")."
                return FloodHint(reason: .way, move: .fill(color), explanation: "Escolha \(name(color)). \(ending)")
            }
            if target == nil { target = count }
        }
        guard let target else { return nil }
        let isProven = FloodSolver(state).atLeast > state.movesLeft, back = state.trail.count - target
        return FloodHint(
            reason: isProven ? .tooLate : .lost, move: .back(back),
            explanation: (isProven ? "As jogadas que restam não bastam. " : "Não achei saída com as jogadas que restam. ")
                + "Volte \(back == 1 ? "1 jogada" : "\(back) jogadas"): dali eu conheço um caminho. Peça outra vez para voltar.")
    }
}
