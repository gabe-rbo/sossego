import SuiteCore

// O raciocínio do solucionador.
//
// Cada traço está em aberto, tem linha ou está vazio. Contam-se as linhas em volta de cada casa e em cada canto
// (zero ou duas), e guardam-se as pontas de cada caminho para saber quando um traço fecharia um laço.
// Um laço só pode fechar se nada fica de fora: nem outra linha, nem um número por cumprir.

/// O que não muda durante o raciocínio, em listas planas para ser rápido. `-1` quer dizer que não há.
struct LoopConstraints: Sendable {
    let clues: [Int]
    /// Quatro por casa.
    let cellEdges: [Int]
    /// Quatro por canto: cima, direita, baixo e esquerda.
    let cornerEdges: [Int]
    /// Dois por traço.
    let edgeCells: [Int]
    /// Dois por traço.
    let edgeCorners: [Int]

    init(_ board: LoopBoard) {
        let (cells, corners) = (board.size, board.corners)
        clues = board.clues.map { $0 ?? -1 }
        cellEdges = cells.points.flatMap(board.edges(around:))
        cornerEdges = corners.points.flatMap { corner in
            GridDirection.allCases.map { board.edge(from: corner, $0) ?? -1 }
        }
        var edgeCells = Array(repeating: -1, count: board.edgeCount * 2)
        for (index, edge) in cellEdges.enumerated() {
            edgeCells[edgeCells[edge * 2] < 0 ? edge * 2 : edge * 2 + 1] = index / 4
        }
        self.edgeCells = edgeCells
        edgeCorners = (0..<board.edgeCount).flatMap { edge in
            let (a, b) = board.ends(of: edge)
            return [corners.index(a), corners.index(b)]
        }
    }
}

/// Uma conclusão sobre um ou mais traços e o que a justifica.
struct LoopStep {
    var technique: LoopTechnique
    var changes: [(edge: Int, isLine: Bool)]
    var cells: [Int] = []
    var corners: [Int] = []
    /// Linhas do caminho que não pode fechar.
    var path: [Int] = []
}

struct LoopPosition: Sendable {
    enum Break: Equatable, Sendable {
        case cell(Int)
        case corner(Int)
        /// Este traço fechou um laço antes da hora.
        case loop(Int)
        /// Não sobrou lugar para nenhum laço.
        case nothingLeft
    }

    private enum Mark: UInt8 { case open, line, blank }

    let constraints: LoopConstraints
    private var marks: [Mark]
    private var cellLines: [Int8]
    private var cellOpen: [Int8]
    private var cornerLines: [Int8]
    private var cornerOpen: [Int8]
    /// Em cada ponta de caminho, a outra ponta. Só vale para cantos com menos de duas linhas.
    private var farEnd: [Int]
    private var pathCount = 0
    /// Números que ainda pedem linhas.
    private var unmetClues: Int
    private(set) var undecided: Int
    /// O laço fechou com tudo cumprido.
    private(set) var isComplete = false
    /// A primeira exigência que ficou impossível.
    private(set) var broken: Break?
    /// Conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Casas (`i`) e cantos (`~i`) que mudaram e precisam ser reexaminados.
    private var queue: [Int] = []
    /// Só linhas novas podem criar um caminho prestes a fechar.
    private var hasNewLines = false

    init(_ board: LoopBoard) {
        constraints = LoopConstraints(board)
        marks = Array(repeating: .open, count: board.edgeCount)
        cellLines = Array(repeating: 0, count: board.size.count)
        cellOpen = Array(repeating: 4, count: board.size.count)
        cornerLines = Array(repeating: 0, count: board.corners.count)
        cornerOpen = board.corners.points.map { Int8(board.edges(at: $0).count) }
        farEnd = Array(0..<board.corners.count)
        unmetClues = board.clues.count { ($0 ?? 0) > 0 }
        undecided = board.edgeCount
        queue = Array(board.clues.indices.filter { board.clues[$0] != nil })
    }

    /// Só faz sentido quando o traço já está decidido.
    func hasLine(_ edge: Int) -> Bool { marks[edge] == .line }
    func isOpen(_ edge: Int) -> Bool { marks[edge] == .open }

    // MARK: Fatos

    mutating func set(_ edge: Int, isLine: Bool) {
        let (a, b) = (constraints.edgeCorners[edge * 2], constraints.edgeCorners[edge * 2 + 1])
        guard marks[edge] == .open else {
            if (marks[edge] == .line) != isLine { broken = broken ?? .corner(a) }
            return
        }
        marks[edge] = isLine ? .line : .blank
        undecided -= 1
        for side in 0..<2 {
            let cell = constraints.edgeCells[edge * 2 + side]
            guard cell >= 0 else { continue }
            cellOpen[cell] -= 1
            let clue = constraints.clues[cell]
            guard clue >= 0 else { continue }
            if isLine {
                cellLines[cell] += 1
                if Int(cellLines[cell]) == clue { unmetClues -= 1 }
                // Acusado já aqui: se este traço fechar o laço, a casa não seria mais reexaminada.
                if Int(cellLines[cell]) > clue { broken = broken ?? .cell(cell) }
            }
            queue.append(cell)
        }
        cornerOpen[a] -= 1
        cornerOpen[b] -= 1
        queue.append(~a)
        queue.append(~b)
        if isLine, broken == nil { addLine(edge, a, b) }
    }

    private mutating func addLine(_ edge: Int, _ a: Int, _ b: Int) {
        hasNewLines = true
        let (before, after) = (cornerLines[a], cornerLines[b])
        cornerLines[a] += 1
        cornerLines[b] += 1
        guard before < 2, after < 2 else {
            broken = broken ?? .corner(before < 2 ? b : a)
            return
        }
        let (farA, farB) = (farEnd[a], farEnd[b])
        if farA == b {
            guard pathCount == 1, unmetClues == 0 else {
                broken = broken ?? .loop(edge)
                return
            }
            close()
            return
        }
        farEnd[farA] = farB
        farEnd[farB] = farA
        pathCount += 1 - Int(before) - Int(after)
    }

    /// O laço está pronto e nada mais pode ter linha.
    private mutating func close() {
        for edge in marks.indices where marks[edge] == .open { marks[edge] = .blank }
        undecided = 0
        isComplete = true
        queue.removeAll(keepingCapacity: true)
    }

    mutating func apply(_ step: LoopStep) {
        for (edge, isLine) in step.changes { set(edge, isLine: isLine) }
    }

    // MARK: Fácil: um número, um canto ou um caminho

    private func openEdges(ofCell cell: Int) -> [Int] {
        (cell * 4 ..< cell * 4 + 4).lazy.map { constraints.cellEdges[$0] }.filter { marks[$0] == .open }
    }

    private func openEdges(atCorner corner: Int) -> [Int] {
        (corner * 4 ..< corner * 4 + 4).lazy.map { constraints.cornerEdges[$0] }.filter { $0 >= 0 && marks[$0] == .open }
    }

    /// `true` se os traços abertos têm linha, `false` se ficam vazios, `nil` se ainda não se sabe.
    private func conclusion(forCell cell: Int) -> Bool? {
        let (clue, lines, open) = (constraints.clues[cell], Int(cellLines[cell]), Int(cellOpen[cell]))
        guard clue >= 0, open > 0 else { return nil }
        return lines == clue ? false : lines + open == clue ? true : nil
    }

    /// O mesmo para um canto, que tem zero ou duas linhas.
    private func conclusion(forCorner corner: Int) -> Bool? {
        let (lines, open) = (cornerLines[corner], cornerOpen[corner])
        guard open > 0 else { return nil }
        return lines == 2 ? false : open == 1 ? lines == 1 : nil
    }

    private func isBroken(cell: Int) -> Bool {
        let clue = constraints.clues[cell]
        return clue >= 0 && (Int(cellLines[cell]) > clue || Int(cellLines[cell] + cellOpen[cell]) < clue)
    }

    private func isBroken(corner: Int) -> Bool {
        cornerLines[corner] > 2 || cornerLines[corner] == 1 && cornerOpen[corner] == 0
    }

    /// Se o traço liga as duas pontas do mesmo caminho e isso deixaria algo de fora.
    /// Se nada ficasse de fora seria uma solução, e então não se conclui nada.
    private func wouldCloseEarly(_ edge: Int) -> Bool {
        let (a, b) = (constraints.edgeCorners[edge * 2], constraints.edgeCorners[edge * 2 + 1])
        guard marks[edge] == .open, cornerLines[a] == 1, cornerLines[b] == 1, farEnd[a] == b else { return false }
        guard pathCount == 1 else { return true }
        let completed = (0..<2).count { side in
            let cell = constraints.edgeCells[edge * 2 + side]
            return cell >= 0 && constraints.clues[cell] == Int(cellLines[cell]) + 1
        }
        return unmetClues > completed
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var next = 0
        while broken == nil, !isComplete {
            if next < queue.count {
                let item = queue[next]
                next += 1
                if item >= 0 {
                    if isBroken(cell: item) {
                        broken = .cell(item)
                    } else if let isLine = conclusion(forCell: item) {
                        chainLength += 1
                        for i in item * 4 ..< item * 4 + 4 where marks[constraints.cellEdges[i]] == .open {
                            set(constraints.cellEdges[i], isLine: isLine)
                            if broken != nil || isComplete { break }
                        }
                    }
                } else {
                    let corner = ~item
                    if isBroken(corner: corner) {
                        broken = .corner(corner)
                    } else if let isLine = conclusion(forCorner: corner) {
                        chainLength += 1
                        for i in corner * 4 ..< corner * 4 + 4 {
                            let edge = constraints.cornerEdges[i]
                            guard edge >= 0, marks[edge] == .open else { continue }
                            set(edge, isLine: isLine)
                            if broken != nil || isComplete { break }
                        }
                    }
                }
                continue
            }
            guard hasNewLines else { break }
            hasNewLines = false
            for edge in marks.indices where wouldCloseEarly(edge) {
                chainLength += 1
                set(edge, isLine: false)
            }
        }
        queue.removeAll(keepingCapacity: true)
        checkRoom()
        return broken == nil
    }

    /// Tudo vazio não é solução.
    private mutating func checkRoom() {
        if broken == nil, undecided == 0, !isComplete { broken = .nothingLeft }
    }

    /// Procura qualquer absurdo já visível, sem deduzir nada.
    mutating func check() {
        guard broken == nil, !isComplete else { return }
        if let cell = constraints.clues.indices.first(where: isBroken(cell:)) {
            broken = .cell(cell)
        } else if let corner = cornerLines.indices.first(where: isBroken(corner:)) {
            broken = .corner(corner)
        } else {
            checkRoom()
        }
    }

    // MARK: Médio: um número e os seus quatro cantos

    /// Experimenta todas as formas de cumprir o número sem deixar ponta solta nem canto cheio demais.
    /// Fica com o que vale em todas, nos lados da casa e nos traços que saem dos cantos dela.
    private func cornerChanges(aroundCell cell: Int) -> [(edge: Int, isLine: Bool)] {
        let clue = constraints.clues[cell]
        guard clue >= 0, cellOpen[cell] > 0 else { return [] }
        let sides = openEdges(ofCell: cell)
        // Os cantos da casa, em ordem: cada um fica entre dois lados seguidos.
        let around = (0..<4).map { constraints.cellEdges[cell * 4 + $0] }
        let corners = (0..<4).map { i in
            let (first, second) = (around[i], around[(i + 1) % 4])
            return [constraints.edgeCorners[first * 2], constraints.edgeCorners[first * 2 + 1]].first {
                $0 == constraints.edgeCorners[second * 2] || $0 == constraints.edgeCorners[second * 2 + 1]
            }!
        }
        let outside = corners.enumerated().map { i, corner in
            openEdges(atCorner: corner).filter { !around.contains($0) }
        }

        /// `nil` quer dizer que já apareceu com e sem linha.
        var results: [Int: Bool?]?
        for choice in 0..<(1 << sides.count) {
            guard Int(cellLines[cell]) + choice.nonzeroBitCount == clue else { continue }
            var values: [Int: Bool] = [:]
            for (i, side) in sides.enumerated() { values[side] = choice >> i & 1 == 1 }
            var isPossible = true
            for (i, corner) in corners.enumerated() {
                let added = [around[i], around[(i + 1) % 4]].count { values[$0] == true }
                let lines = Int(cornerLines[corner]) + added
                if lines > 2 || lines == 1 && outside[i].isEmpty {
                    isPossible = false
                    break
                }
                if lines == 2 {
                    for edge in outside[i] { values[edge] = false }
                } else if outside[i].count == 1 {
                    values[outside[i][0]] = lines == 1
                }
            }
            guard isPossible else { continue }
            if let known = results {
                results = Dictionary(uniqueKeysWithValues: known.map { edge, value in
                    (edge, value != nil && values[edge] == value ? value : nil)
                })
            } else {
                results = values.mapValues(Optional.some)
            }
        }
        return (results ?? [:]).compactMap { edge, value in value.map { (edge, $0) } }.sorted { $0.edge < $1.edge }
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe um valor para o traço. Se isso leva a um absurdo, vale o contrário.
    private func refute(_ edge: Int, isLine: Bool) -> LoopPosition? {
        var trial = self
        trial.chainLength = 0
        trial.set(edge, isLine: isLine)
        return trial.propagate() ? nil : trial
    }

    private func refutationStep() -> LoopStep? {
        var best: (edge: Int, isLine: Bool, trial: LoopPosition)?
        for edge in marks.indices where marks[edge] == .open {
            for isLine in [true, false] {
                guard let trial = refute(edge, isLine: isLine), trial.chainLength < best?.trial.chainLength ?? .max
                else { continue }
                best = (edge, isLine, trial)
            }
        }
        return best.map { edge, isLine, trial in
            var step = LoopStep(technique: .refuted, changes: [(edge, !isLine)])
            switch trial.broken! {
            case .cell(let cell): step.cells = [cell]
            case .corner(let corner): step.corners = [corner]
            case .loop(let last): step.path = trial.path(closedBy: last)
            case .nothingLeft: break
            }
            return step
        }
    }

    /// As linhas entre as duas pontas de um traço, sem contar com ele.
    private func path(closedBy edge: Int) -> [Int] {
        var path: [Int] = []
        var (corner, last) = (constraints.edgeCorners[edge * 2], edge)
        while true {
            let next = (0..<4).lazy.map { constraints.cornerEdges[corner * 4 + $0] }
                .first { $0 >= 0 && $0 != last && marks[$0] == .line }
            guard let next, next != edge else { return path }
            path.append(next)
            let (a, b) = (constraints.edgeCorners[next * 2], constraints.edgeCorners[next * 2 + 1])
            (corner, last) = (a == corner ? b : a, next)
        }
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples. Linhas vêm uma de cada vez; os traços vazios que
    /// saem do mesmo argumento vêm todos juntos, porque são muitos e pouco interessantes.
    func nextStep(upTo difficulty: LoopDifficulty) -> LoopStep? {
        let cells = constraints.clues.indices, corners = cornerLines.indices
        if let cell = cells.first(where: { conclusion(forCell: $0) == true }) {
            return LoopStep(technique: .clueNeedsAll, changes: openEdges(ofCell: cell).map { ($0, true) }, cells: [cell])
        }
        if let corner = corners.first(where: { conclusion(forCorner: $0) == true }) {
            return LoopStep(
                technique: .lineContinues, changes: openEdges(atCorner: corner).map { ($0, true) }, corners: [corner])
        }
        func blanks(_ edges: [Int]) -> [(edge: Int, isLine: Bool)] { Set(edges).sorted().map { ($0, false) } }
        let complete = cells.filter { conclusion(forCell: $0) == false }
        if !complete.isEmpty {
            return LoopStep(
                technique: .clueComplete, changes: blanks(complete.flatMap(openEdges(ofCell:))), cells: complete)
        }
        let full = corners.filter { cornerLines[$0] == 2 && cornerOpen[$0] > 0 }
        if !full.isEmpty {
            return LoopStep(
                technique: .cornerComplete, changes: blanks(full.flatMap(openEdges(atCorner:))), corners: full)
        }
        let dead = corners.filter { conclusion(forCorner: $0) == false }
        if !dead.isEmpty {
            return LoopStep(technique: .deadEnd, changes: blanks(dead.flatMap(openEdges(atCorner:))), corners: dead)
        }
        if let edge = marks.indices.first(where: wouldCloseEarly) {
            return LoopStep(technique: .wouldCloseLoop, changes: [(edge, false)], path: path(closedBy: edge))
        }
        guard difficulty >= .medium else { return nil }
        // Prefere as que mostram alguma linha.
        let combined = cells.lazy.map { ($0, cornerChanges(aroundCell: $0)) }.filter { !$0.1.isEmpty }
        if let (cell, changes) = combined.first(where: { $0.1.contains(where: \.isLine) }) ?? combined.first {
            return LoopStep(technique: .clueAndCorners, changes: changes, cells: [cell])
        }
        return difficulty >= .hard ? refutationStep() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: LoopDifficulty) -> Bool {
        guard propagate() else { return false }
        while !isComplete, difficulty >= .medium {
            var isStuck = true
            for cell in constraints.clues.indices where !isComplete {
                let changes = cornerChanges(aroundCell: cell)
                guard !changes.isEmpty else { continue }
                isStuck = false
                for (edge, isLine) in changes { set(edge, isLine: isLine) }
                guard propagate() else { return false }
            }
            if !isStuck { continue }
            guard difficulty >= .hard else { break }
            let before = undecided
            guard refuteAll() else { return false }
            if undecided == before { break }
        }
        return true
    }

    /// Passa uma vez por todos os traços abertos, supondo linha e vazio em cada um.
    /// Devolve `false` se achou um absurdo que não depende de suposição.
    mutating func refuteAll() -> Bool {
        for edge in marks.indices where marks[edge] == .open {
            let isLine: Bool
            if refute(edge, isLine: true) != nil {
                isLine = false
            } else if refute(edge, isLine: false) != nil {
                isLine = true
            } else {
                continue
            }
            set(edge, isLine: isLine)
            guard propagate() else { return false }
        }
        return true
    }

    /// Um bom traço para dividir a busca: a continuação de um caminho ou, sem nenhum, um lado do número com menos
    /// traços abertos.
    var branchingEdge: Int? {
        let ends = cornerLines.indices.filter { cornerLines[$0] == 1 && cornerOpen[$0] > 0 }
        if let end = ends.min(by: { cornerOpen[$0] < cornerOpen[$1] }) { return openEdges(atCorner: end).first }
        let cells = constraints.clues.indices.filter { constraints.clues[$0] > 0 && cellOpen[$0] > 0 }
        if let cell = cells.min(by: { cellOpen[$0] < cellOpen[$1] }) { return openEdges(ofCell: cell).first }
        return marks.firstIndex(of: .open)
    }
}
