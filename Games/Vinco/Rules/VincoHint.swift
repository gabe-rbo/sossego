import SuiteCore

/// A próxima dobra de um caminho que cabe nas que restam, ou até onde voltar.
public struct VincoHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        case way
        /// Provado: daqui não dá mais.
        case tooLate
        /// Não foi achado um caminho, sem prova de que ele não existe.
        case lost
    }

    public let reason: Reason
    public let move: VincoMove
    public let explanation: String
}

extension VincoRules {
    /// Mais fundo que isto a busca demoraria demais.
    static let hintDepth = 5

    public static func hint(for state: VincoState) -> VincoHint? {
        guard !status(of: state).isFinished else { return nil }
        // O papel só diminui. No formato exato, menor que o tracejado é tarde demais, com qualquer número de dobras.
        var isProven = state.goal == .shape && state.paper.area <= state.target.area
        // Entre caminhos do mesmo tamanho, vale mais um que se pudesse ver no tracejado.
        let creases = state.target.visibleCreases
        let folds = Fold.ready.filter { creases.contains($0.fold.crease) } + Fold.ready.filter { !creases.contains($0.fold.crease) }
        let solver = VincoSolver(target: state.target, table: state.table, goal: state.goal, folds: folds)
        for count in (0...state.trail.count).reversed() {
            let position = state.position(after: count), left = position.foldsLeft ?? .max
            var path: [Fold]?
            switch solver.solve(from: position.paper, within: min(left, hintDepth)) {
            case .found(let folds): path = folds
            case .none: if count == state.trail.count, left <= hintDepth { isProven = true }
            case .cancelled: return nil
            }
            guard let path else { continue }
            if count == state.trail.count, let fold = path.first {
                let rest = path.count - 1
                let ending = rest == 0 ? "Com isso termina." : "Depois, dá para terminar em mais \(rest) \(rest == 1 ? "dobra" : "dobras")."
                return VincoHint(reason: .way, move: .fold(fold), explanation: "Dobre na reta azul, levando \(fold.movedName). \(ending)")
            }
            let back = state.trail.count - count
            return VincoHint(
                reason: isProven ? .tooLate : .lost, move: .back(back),
                explanation: (isProven ? "Daqui não dá mais. " : "Não achei saída daqui. ")
                    + "Abra \(back == 1 ? "1 dobra" : "\(back) dobras"): dali eu conheço um caminho. Peça outra vez para abrir.")
        }
        return nil
    }
}

extension Fold {
    /// O pedaço que se levanta, com o artigo.
    public var movedName: String {
        switch (crease.axis, movesLow) {
        case (.vertical, true): "o lado esquerdo"
        case (.vertical, false): "o lado direito"
        case (.horizontal, true): "a parte de cima"
        case (.horizontal, false): "a parte de baixo"
        case (.rising, true): "a ponta de cima, à esquerda"
        case (.rising, false): "a ponta de baixo, à direita"
        case (.falling, true): "a ponta de baixo, à esquerda"
        case (.falling, false): "a ponta de cima, à direita"
        }
    }
}
