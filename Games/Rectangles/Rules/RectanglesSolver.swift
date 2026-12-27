import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum RectanglesTechnique: CaseIterable, Sendable {
    /// O retângulo do número só cabe em uma posição.
    case onlyShape
    /// Só um retângulo alcança a casa.
    case onlyCover
    /// O mesmo, depois de ver as casas que já têm dono.
    case claimed
    /// Todas as outras posições do retângulo levam a um absurdo.
    case onlySurvivor

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: RectanglesDifficulty {
        switch self {
        case .onlyShape, .onlyCover: .easy
        case .claimed: .medium
        case .onlySurvivor: .hard
        }
    }
}

/// Um retângulo justificado.
public struct RectanglesStep: Equatable, Sendable {
    public let technique: RectanglesTechnique
    public let piece: RectanglesPiece
    /// A casa que só este retângulo alcança.
    public var cell: GridPoint?
    /// As outras posições, descartadas por suposição.
    public var rejected: [RectanglesPiece] = []
}

/// O que se sabe em um momento do raciocínio: as posições que ainda servem para o retângulo de cada número.
struct RectanglesPosition: Sendable {
    private let size: GridSize
    /// Na ordem dos números no tabuleiro.
    private var choices: [[RectanglesPiece]]
    private(set) var placed: [RectanglesPiece?]
    /// Linha por linha, se a casa já está em um retângulo decidido.
    private var isCovered: [Bool]
    private(set) var isBroken = false
    /// Retângulos postos por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ board: RectanglesBoard) {
        size = board.size
        isCovered = Array(repeating: false, count: size.count)
        let size = board.size
        choices = size.points.compactMap { cell in
            guard let area = board.number(at: cell) else { return nil }
            var result: [RectanglesPiece] = []
            for rows in 1...area where area % rows == 0 && rows <= size.rows && area / rows <= size.columns {
                let columns = area / rows
                for row in max(0, cell.row - rows + 1)...cell.row {
                    for column in max(0, cell.column - columns + 1)...cell.column {
                        let piece = RectanglesPiece(row: row, column: column, rows: rows, columns: columns)
                        if piece.fits(in: size), board.numbers(in: piece).count == 1 { result.append(piece) }
                    }
                }
            }
            return result
        }
        placed = Array(repeating: nil, count: choices.count)
        isBroken = choices.contains { $0.isEmpty }
    }

    var isComplete: Bool { !isBroken && !placed.contains(nil) }
    var freeCount: Int { isCovered.count { !$0 } }

    // MARK: Fatos

    mutating func place(_ piece: RectanglesPiece) {
        // A posição já exclui retângulos com mais de um número, então o dono é único.
        guard let owner = choices.firstIndex(where: { $0.contains(piece) }) else {
            isBroken = true
            return
        }
        guard placed[owner] == nil else { return }
        placed[owner] = piece
        choices[owner] = [piece]
        for cell in piece.points { isCovered[size.index(cell)] = true }
        for other in choices.indices where other != owner {
            choices[other].removeAll { $0.overlaps(piece) }
            if choices[other].isEmpty { isBroken = true }
        }
    }

    // MARK: Conclusões

    /// Retângulos sem alternativa, ou `nil` se algum número ficou sem lugar ou alguma casa sem dono.
    private func forced(_ choices: [[RectanglesPiece]], _ technique: RectanglesTechnique?) -> [RectanglesStep]? {
        var steps: [RectanglesStep] = []
        var covers = Array(repeating: 0, count: size.count), last: [RectanglesPiece?] = Array(repeating: nil, count: size.count)
        for (owner, pieces) in choices.enumerated() where placed[owner] == nil {
            guard !pieces.isEmpty else { return nil }
            if pieces.count == 1 { steps.append(RectanglesStep(technique: technique ?? .onlyShape, piece: pieces[0])) }
            for piece in pieces {
                for row in piece.row..<piece.row + piece.rows {
                    for index in row * size.columns + piece.column ..< row * size.columns + piece.column + piece.columns {
                        covers[index] += 1
                        last[index] = piece
                    }
                }
            }
        }
        for index in covers.indices where !isCovered[index] {
            guard covers[index] > 0 else { return nil }
            guard covers[index] == 1, let piece = last[index], !steps.contains(where: { $0.piece == piece }) else { continue }
            steps.append(RectanglesStep(technique: technique ?? .onlyCover, piece: piece, cell: size.point(index)))
        }
        return steps
    }

    /// Tira as posições que cobrem casas de outro número: as que todas as posições dele têm em comum
    /// e as que só ele alcança. `nil` se algum número fica sem posição.
    private func claimed() -> [[RectanglesPiece]]? {
        var choices = choices
        var changed = true
        while changed {
            changed = false
            func keep(_ owner: Int, _ test: (RectanglesPiece) -> Bool) {
                let rest = choices[owner].filter(test)
                if rest.count != choices[owner].count {
                    choices[owner] = rest
                    changed = true
                }
            }
            for owner in choices.indices where placed[owner] == nil {
                guard let first = choices[owner].first else { return nil }
                guard let common = choices[owner].dropFirst().reduce(first, { $0?.intersection($1) }) else { continue }
                for other in choices.indices where other != owner && placed[other] == nil { keep(other) { !$0.overlaps(common) } }
            }
            // -1 é nenhum dono; -2, mais de um.
            var owners = Array(repeating: -1, count: size.count)
            for (owner, pieces) in choices.enumerated() where placed[owner] == nil {
                for piece in pieces {
                    for row in piece.row..<piece.row + piece.rows {
                        for index in row * size.columns + piece.column ..< row * size.columns + piece.column + piece.columns
                        where owners[index] != owner { owners[index] = owners[index] == -1 ? owner : -2 }
                    }
                }
            }
            for (index, owner) in owners.enumerated() where !isCovered[index] && owner != -2 {
                guard owner >= 0 else { return nil }
                let cell = size.point(index)
                keep(owner) { $0.contains(cell) }
            }
            if choices.contains(where: \.isEmpty) { return nil }
        }
        return choices
    }

    /// Põe todos os retângulos sem alternativa. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        while !isBroken {
            guard let steps = forced(choices, nil) else {
                isBroken = true
                break
            }
            if steps.isEmpty { return true }
            for step in steps where !isBroken {
                place(step.piece)
                chainLength += 1
            }
        }
        return false
    }

    /// Números em que só uma posição resiste, com as outras derrubadas uma a uma. Com `shortest`, só o mais fácil de acompanhar.
    private func survivors(_ choices: [[RectanglesPiece]], shortest: Bool) -> [RectanglesStep] {
        var found: [(step: RectanglesStep, work: Int)] = []
        for (owner, pieces) in choices.enumerated() where placed[owner] == nil {
            var alive: [RectanglesPiece] = [], work = 0
            for piece in pieces where alive.count < 2 {
                var trial = self
                trial.choices = choices
                trial.chainLength = 0
                trial.place(piece)
                if trial.propagate() { alive.append(piece) } else { work += trial.chainLength + 1 }
            }
            guard alive.count == 1 else { continue }
            found.append((RectanglesStep(technique: .onlySurvivor, piece: alive[0], rejected: pieces.filter { $0 != alive[0] }), work))
        }
        guard shortest else { return found.map(\.step) }
        return found.min { $0.work < $1.work }.map { [$0.step] } ?? []
    }

    /// As conclusões da técnica mais simples que ainda conclui algo, ou `nil` se há um absurdo.
    func steps(upTo difficulty: RectanglesDifficulty, shortest: Bool) -> [RectanglesStep]? {
        guard !isBroken, let easy = forced(choices, nil) else { return nil }
        guard easy.isEmpty, difficulty >= .medium else { return easy }
        guard let claimed = claimed(), let medium = forced(claimed, .claimed) else { return nil }
        guard medium.isEmpty, difficulty >= .hard else { return medium }
        return survivors(claimed, shortest: shortest)
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que dar um passo por vez, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: RectanglesDifficulty) -> Bool {
        while propagate() {
            guard let steps = steps(upTo: difficulty, shortest: false) else { return false }
            if steps.isEmpty { return true }
            for step in steps where !isBroken { place(step.piece) }
        }
        return false
    }

    /// As posições do número com menos delas, para dividir a busca.
    var branches: [RectanglesPiece]? {
        choices.indices.filter { placed[$0] == nil }.min { choices[$0].count < choices[$1].count }.map { choices[$0] }
    }
}

public enum RectanglesSolver {
    public enum Outcome: Equatable, Sendable {
        /// Como cada passo é uma prova, esta é a única solução.
        case solved(Set<RectanglesPiece>)
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro vazio.
    public static func deduce(_ board: RectanglesBoard, upTo difficulty: RectanglesDifficulty) -> (steps: [RectanglesStep], outcome: Outcome) {
        var position = RectanglesPosition(board)
        var steps: [RectanglesStep] = []
        while let found = position.steps(upTo: difficulty, shortest: true) {
            guard let step = found.first else {
                return (steps, position.isComplete ? .solved(Set(position.placed.compactMap(\.self))) : .stuck)
            }
            steps.append(step)
            position.place(step.piece)
        }
        return (steps, .contradiction)
    }

    /// Onde o nível para, ou `nil` se o tabuleiro é impossível.
    static func reach(_ board: RectanglesBoard, upTo difficulty: RectanglesDifficulty) -> RectanglesPosition? {
        var position = RectanglesPosition(board)
        return position.deduceAll(upTo: difficulty) ? position : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: RectanglesBoard) -> RectanglesDifficulty? {
        RectanglesDifficulty.allCases.first { reach(board, upTo: $0)?.isComplete == true }
    }

    /// A única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: RectanglesBoard) -> Set<RectanglesPiece>? {
        guard let position = reach(board, upTo: .hard) else { return nil }
        if position.isComplete { return Set(position.placed.compactMap(\.self)) }
        return if case .unique(let pieces) = solutions(of: board) { pieces } else { nil }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique(Set<RectanglesPiece>)
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições. Usa só as regras do nível fácil.
    public static func solutions(of board: RectanglesBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(RectanglesPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<RectanglesPiece>] = []

        mutating func explore(_ start: RectanglesPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let branches = position.branches else {
                found.append(Set(position.placed.compactMap(\.self)))
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for piece in branches {
                var branch = position
                branch.place(piece)
                explore(branch)
            }
        }
    }
}
