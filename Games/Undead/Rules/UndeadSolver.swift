import SuiteCore

public enum UndeadSolver {
    public enum Outcome: Equatable, Sendable {
        /// Um monstro por casa. Como cada passo é uma prova, esta é a única solução.
        case solved([UndeadMark])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro vazio.
    public static func deduce(_ board: UndeadBoard, upTo difficulty: UndeadDifficulty) -> (steps: [UndeadStep], outcome: Outcome) {
        var position = UndeadPosition(board)
        var steps: [UndeadStep] = []
        while let step = position.nextStep(upTo: difficulty) {
            steps.append(step)
            position.apply(step.changes)
        }
        if position.broken != nil { return (steps, .contradiction) }
        return (steps, position.openCount == 0 ? .solved(position.marks) : .stuck)
    }

    /// Quantas casas o nível deixa sem decidir, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: UndeadBoard, upTo difficulty: UndeadDifficulty) -> Int? {
        var position = UndeadPosition(board)
        return position.deduceAll(upTo: difficulty) ? position.openCount : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    public static func difficulty(of board: UndeadBoard) -> UndeadDifficulty? {
        UndeadDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    /// A única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: UndeadBoard) -> [UndeadMark]? {
        var position = UndeadPosition(board)
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.openCount == 0 { return position.marks }
        guard case .unique(let marks) = solutions(of: board) else { return nil }
        return marks
    }

    public enum Solutions: Equatable, Sendable {
        case impossible
        case unique([UndeadMark])
        case multiple
        /// A busca passou do limite: nada foi provado.
        case unknown
    }

    /// Conta as soluções até duas, por tentativa e retrocesso, só com as regras fáceis.
    public static func solutions(of board: UndeadBoard, nodeLimit: Int = 200_000) -> Solutions {
        var nodes = 0, found: [[UndeadMark]] = []
        /// Devolve `false` para encerrar a busca.
        func search(_ start: UndeadPosition) -> Bool {
            nodes += 1
            guard nodes <= nodeLimit, !Task.isCancelled else { return false }
            var position = start
            guard position.propagate() else { return true }
            guard let cell = position.structure.cells.filter({ position.choices[$0].nonzeroBitCount > 1 })
                .min(by: { position.choices[$0].nonzeroBitCount < position.choices[$1].nonzeroBitCount })
            else {
                found.append(position.marks)
                return found.count < 2
            }
            for monster in UndeadMonster.allCases where position.choices[cell] >> monster.rawValue & 1 == 1 {
                var next = position
                next.apply([.init(cell: cell, mark: UndeadMark(monster))])
                guard search(next) else { return false }
            }
            return true
        }
        let isComplete = search(UndeadPosition(board))
        if found.count > 1 { return .multiple }
        guard isComplete else { return .unknown }
        return found.first.map(Solutions.unique) ?? .impossible
    }
}
