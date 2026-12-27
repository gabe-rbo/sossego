import LoopRules
import SuiteCore

/// Conta soluções sem nada em comum com o solucionador, e alcança tabuleiros de 10 × 10 em décimos de segundo.
/// Em 14 × 14 pode levar minutos, por isso há um limite.
///
/// Varre os cantos em ordem de leitura e decide, em cada um, o traço à direita e o de baixo. Entre um canto e o
/// próximo só importa a fronteira: em que colunas uma linha desce, quais dessas linhas são pontas do mesmo caminho
/// e quais casas da fileira têm linha em cima. Situações iguais se somam, então nada é percorrido duas vezes.
enum SweepCounter {
    /// Tudo em um inteiro, porque são muitas.
    private struct Frontier: Hashable {
        private var bits: UInt64 = 0

        private func value(_ shift: Int) -> Int { Int(bits >> UInt64(shift) & 3) }
        private mutating func set(_ value: Int, _ shift: Int) {
            bits = bits & ~(3 << UInt64(shift)) | UInt64(value) << UInt64(shift)
        }

        /// A linha que chega pela esquerda: 0 sem linha, 1 ponta esquerda e 2 ponta direita de um caminho.
        var right: Int {
            get { value(0) }
            set { set(newValue, 0) }
        }

        /// O laço já fechou e nada mais pode ter linha.
        var isClosed: Bool {
            get { value(2) != 0 }
            set { set(newValue ? 1 : 0, 2) }
        }

        /// A linha que desce em uma coluna, com os mesmos valores de `right`.
        subscript(down column: Int) -> Int {
            get { value(4 + 2 * column) }
            set { set(newValue, 4 + 2 * column) }
        }

        /// Se há linha no topo de uma casa da fileira de cima do canto atual.
        subscript(top column: Int) -> Bool {
            get { value(36 + 2 * column) != 0 }
            set { set(newValue ? 1 : 0, 36 + 2 * column) }
        }

        /// Se não há nenhuma linha descendo.
        var hasNoLines: Bool { bits >> 4 & 0xFFFF_FFFF == 0 }
    }

    /// Quantas soluções o tabuleiro tem, parando de contar em `limit`.
    /// `nil` se em algum canto houver mais de `mostStates` situações diferentes.
    static func count(_ board: LoopBoard, limit: Int = 2, mostStates: Int = 1_000_000) -> Int? {
        let (rows, columns) = (board.size.rows, board.size.columns)
        precondition(columns <= 14, "não cabe na fronteira")
        var states = [Frontier(): 1]
        for row in 0...rows {
            for column in 0...columns {
                var next: [Frontier: Int] = [:]
                for (state, ways) in states {
                    for goesRight in [false, true] where !goesRight || column < columns {
                        for goesDown in [false, true] where !goesDown || row < rows {
                            // A casa acima e à direita do canto fica completa com o traço à direita dele.
                            if row > 0, column < columns, let clue = board.clue(at: GridPoint(row - 1, column)) {
                                let sides = [state[top: column], state[down: column] != 0, state[down: column + 1] != 0, goesRight]
                                guard sides.count(where: \.self) == clue else { continue }
                            }
                            guard var after = join(state, column, goesRight, goesDown) else { continue }
                            // Sem número, o topo não importa. Esquecê-lo junta mais situações.
                            if column < columns {
                                after[top: column] = goesRight && board.clue(at: GridPoint(row, column)) != nil
                            }
                            next[after] = min(limit, next[after, default: 0] + ways)
                        }
                    }
                }
                guard next.count <= mostStates else { return nil }
                states = next
            }
        }
        return min(limit, states.filter(\.key.isClosed).values.reduce(0, +))
    }

    /// Liga no canto as linhas que chegam de cima e da esquerda às que saem.
    private static func join(_ state: Frontier, _ column: Int, _ goesRight: Bool, _ goesDown: Bool) -> Frontier? {
        let (above, left) = (state[down: column], state.right)
        let lines = [above != 0, left != 0, goesRight, goesDown].count(where: \.self)
        guard lines == 0 || lines == 2 && !state.isClosed else { return nil }
        var next = state
        next.right = 0
        next[down: column] = 0
        // A fronteira em ordem: colunas já passadas, a linha da esquerda, a de cima e as colunas seguintes.
        switch (above != 0, left != 0) {
        case (false, false):
            if lines == 2 { (next[down: column], next.right) = (1, 2) }
        case (true, false), (false, true):
            let end = max(above, left)
            if goesRight { next.right = end } else { next[down: column] = end }
        case (true, true):
            switch (left, above) {
            case (1, 2):
                // As duas pontas do mesmo caminho: o laço fecha, e só pode se não há outro.
                guard next.hasNoLines else { return nil }
                next.isClosed = true
            case (2, 1):
                break
            case (1, 1):
                // O par da ponta de cima passa a ser a ponta esquerda.
                next[down: partner(from: column, step: 1, opening: 1, next)] = 1
            default:
                next[down: partner(from: column, step: -1, opening: 2, next)] = 2
            }
        }
        return next
    }

    /// Como parênteses: anda até fechar o par.
    private static func partner(from column: Int, step: Int, opening: Int, _ frontier: Frontier) -> Int {
        var (index, depth) = (column, 1)
        while depth > 0 {
            index += step
            let line = frontier[down: index]
            if line == opening { depth += 1 } else if line != 0 { depth -= 1 }
        }
        return index
    }
}
