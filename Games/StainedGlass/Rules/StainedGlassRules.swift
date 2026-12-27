import SuiteCore

/// Vitral: troque cacos vizinhos para alinhar três ou mais da mesma cor.
public enum StainedGlassRules: GameRules {
    public typealias Options = StainedGlassOptions
    public typealias State = StainedGlassState
    public typealias Move = PaneSwap

    public static let rulesVersion = 1
    public static let defaultOptions = StainedGlassOptions()

    /// Um quadro do que acontece numa jogada, para a tela mostrar em ordem. `nil` é casa vazia.
    public typealias Frame = [Pane?]

    public static func newGame(options: StainedGlassOptions, seed: UInt64) throws -> StainedGlassState {
        var state = StainedGlassState(
            colors: options.colors, mode: options.mode, random: SeededGenerator(seed: seed))
        fill(&state)
        return state
    }

    public static func applying(_ move: PaneSwap, to state: StainedGlassState) -> StainedGlassState? {
        resolve(move, in: state)?.state
    }

    public static func status(of state: StainedGlassState) -> GameStatus {
        state.movesLeft == 0 ? .finished(.lost) : .playing
    }

    // MARK: Jogada

    /// A posição final e os quadros do caminho, ou `nil` se a troca não vale.
    public static func resolve(_ move: PaneSwap, in state: StainedGlassState)
        -> (state: StainedGlassState, frames: [Frame])?
    {
        guard status(of: state) == .playing, isNeighbor(move.from, move.to) else { return nil }
        var next = state
        next.panes.swapAt(move.from, move.to)
        var frames: [Frame] = [next.panes]

        let involved = [next.panes[move.from], next.panes[move.to]]
        var opening: Set<Int>?
        if involved.contains(where: { $0.special == .rose }) {
            // A rosácea leva a cor do caco com que foi trocada; duas rosáceas levam tudo.
            if involved.allSatisfy({ $0.special == .rose }) {
                opening = Set(next.panes.indices)
            } else {
                let rose = involved[0].special == .rose ? move.from : move.to
                let color = next.panes[rose == move.from ? move.to : move.from].color
                opening = Set(next.panes.indices.filter { next.panes[$0].color == color && next.panes[$0].special != .rose })
                opening?.insert(rose)
            }
        } else if runs(in: next.panes).isEmpty {
            return nil
        }

        var cascade = 1
        while true {
            var cleared: Set<Int>
            var created: [Int: Pane.Special] = [:]
            if let first = opening {
                cleared = first
                opening = nil
            } else {
                let found = runs(in: next.panes)
                if found.isEmpty { break }
                cleared = Set(found.flatMap(\.indices))
                created = specials(from: found, moved: cascade == 1 ? [move.to, move.from] : [])
            }
            expand(&cleared, in: next.panes, sparing: Set(created.keys))
            next.score += (cleared.count) * 10 * cascade
            next.bestCascade = max(next.bestCascade, cascade)

            var holes: Frame = next.panes
            for (index, special) in created {
                next.panes[index].special = special
                if special == .rose { next.panes[index].color = -1 }
                holes[index] = next.panes[index]
                cleared.remove(index)
            }
            for index in cleared { holes[index] = nil }
            frames.append(holes)
            drop(holes, into: &next)
            frames.append(next.panes)
            cascade += 1
        }

        next.movesLeft = next.movesLeft.map { $0 - 1 }
        next.lastSwap = move
        if !hasMove(next.panes) {
            shuffle(&next)
            frames.append(next.panes)
        }
        return (next, frames)
    }

    public static func isNeighbor(_ a: Int, _ b: Int) -> Bool {
        let size = StainedGlassState.size
        guard (0..<size.count).contains(a), (0..<size.count).contains(b) else { return false }
        let (from, to) = (size.point(a), size.point(b))
        return abs(from.row - to.row) + abs(from.column - to.column) == 1
    }

    /// Uma troca que vale, para quem está procurando; a primeira na ordem das casas.
    public static func anyMove(in state: StainedGlassState) -> PaneSwap? { moves(in: state.panes).first { _ in true } }

    public static func legalMoves(in state: StainedGlassState) -> [PaneSwap] {
        status(of: state) == .playing ? Array(moves(in: state.panes)) : []
    }

    // MARK: Fileiras

    struct Run {
        var indices: [Int]
        var isHorizontal: Bool
    }

    /// Três ou mais da mesma cor em linha. A rosácea não tem cor e não entra.
    static func runs(in panes: [Pane]) -> [Run] {
        let size = StainedGlassState.size
        var found: [Run] = []
        for isHorizontal in [true, false] {
            let (lines, length) = isHorizontal ? (size.rows, size.columns) : (size.columns, size.rows)
            for line in 0..<lines {
                let cells = (0..<length).map { isHorizontal ? line * size.columns + $0 : $0 * size.columns + line }
                var start = 0
                for position in 1...length {
                    if position < length, panes[cells[position]].color == panes[cells[start]].color { continue }
                    if position - start >= 3, panes[cells[start]].color >= 0 {
                        found.append(Run(indices: Array(cells[start..<position]), isHorizontal: isHorizontal))
                    }
                    start = position
                }
            }
        }
        return found
    }

    /// Que cacos especiais nascem das fileiras: rosácea de cinco, estouro num cruzamento, faixa de quatro.
    private static func specials(from runs: [Run], moved: [Int]) -> [Int: Pane.Special] {
        var created: [Int: Pane.Special] = [:]
        func spot(_ run: Run) -> Int { moved.first { run.indices.contains($0) } ?? run.indices[run.indices.count / 2] }
        var used = Set<Int>()
        for (number, run) in runs.enumerated() where run.indices.count >= 5 {
            created[spot(run)] = .rose
            used.insert(number)
        }
        for (first, a) in runs.enumerated() where a.isHorizontal && !used.contains(first) {
            for (second, b) in runs.enumerated() where !b.isHorizontal && !used.contains(second) && !used.contains(first) {
                if let crossing = a.indices.first(where: b.indices.contains) {
                    created[crossing] = .burst
                    used.formUnion([first, second])
                }
            }
        }
        for (number, run) in runs.enumerated() where run.indices.count == 4 && !used.contains(number) {
            created[spot(run)] = run.isHorizontal ? .row : .column
        }
        return created
    }

    /// Soma o que os especiais atingidos levam junto, em cadeia.
    private static func expand(_ cleared: inout Set<Int>, in panes: [Pane], sparing created: Set<Int>) {
        let size = StainedGlassState.size
        var pending = cleared.sorted()
        while let index = pending.popLast() {
            let point = size.point(index)
            let reach: [Int] = switch panes[index].special {
            case .plain: []
            case .row: (0..<size.columns).map { point.row * size.columns + $0 }
            case .column: (0..<size.rows).map { $0 * size.columns + point.column }
            case .burst:
                (-1...1).flatMap { dy in (-1...1).map { dx in GridPoint(point.row + dy, point.column + dx) } }
                    .filter(size.contains).map(size.index)
            case .rose:
                // Atingida de fora, leva a cor mais comum.
                commonestColor(in: panes).map { color in panes.indices.filter { panes[$0].color == color } } ?? []
            }
            for other in reach where !cleared.contains(other) {
                cleared.insert(other)
                pending.append(other)
            }
        }
    }

    private static func commonestColor(in panes: [Pane]) -> Int? {
        var counts: [Int: Int] = [:]
        for pane in panes where pane.color >= 0 { counts[pane.color, default: 0] += 1 }
        return counts.keys.sorted().max { counts[$0]! < counts[$1]! }
    }

    // MARK: Queda e reposição

    /// Os cacos descem para as casas vazias e outros entram por cima.
    private static func drop(_ holes: Frame, into state: inout StainedGlassState) {
        let size = StainedGlassState.size
        for column in 0..<size.columns {
            var row = size.rows - 1
            for source in stride(from: size.rows - 1, through: 0, by: -1) {
                if let pane = holes[source * size.columns + column] {
                    state.panes[row * size.columns + column] = pane
                    row -= 1
                }
            }
            while row >= 0 {
                state.panes[row * size.columns + column] = newPane(&state)
                row -= 1
            }
        }
    }

    private static func newPane(_ state: inout StainedGlassState) -> Pane {
        defer { state.nextID += 1 }
        return Pane(id: state.nextID, color: state.random.int(below: state.colors))
    }

    /// Um campo novo sem fileiras prontas e com pelo menos uma troca.
    private static func fill(_ state: inout StainedGlassState) {
        let size = StainedGlassState.size
        repeat {
            state.panes = []
            for index in 0..<size.count {
                var pane = newPane(&state)
                let point = size.point(index)
                // Evita nascer um trio: olha os dois à esquerda e os dois acima.
                while (point.column >= 2 && state.panes[index - 1].color == pane.color
                    && state.panes[index - 2].color == pane.color)
                    || (point.row >= 2 && state.panes[index - size.columns].color == pane.color
                        && state.panes[index - 2 * size.columns].color == pane.color)
                {
                    pane.color = state.random.int(below: state.colors)
                }
                state.panes.append(pane)
            }
        } while !hasMove(state.panes)
    }

    /// Sem nenhuma troca possível, os cacos são embaralhados, sem perder os especiais.
    private static func shuffle(_ state: inout StainedGlassState) {
        for _ in 0..<200 {
            state.panes = state.random.shuffled(state.panes)
            if runs(in: state.panes).isEmpty, hasMove(state.panes) { return }
        }
        // Não deu para arrumar os mesmos cacos: entra um campo novo.
        fill(&state)
    }

    // MARK: Trocas possíveis

    private static func moves(in panes: [Pane]) -> some Sequence<PaneSwap> {
        let size = StainedGlassState.size
        return (0..<size.count).lazy.flatMap { index -> [PaneSwap] in
            let point = size.point(index)
            var swaps: [PaneSwap] = []
            if point.column + 1 < size.columns { swaps.append(PaneSwap(index, index + 1)) }
            if point.row + 1 < size.rows { swaps.append(PaneSwap(index, index + size.columns)) }
            return swaps.filter { swap in
                if panes[swap.from].special == .rose || panes[swap.to].special == .rose { return true }
                var trial = panes
                trial.swapAt(swap.from, swap.to)
                return !runs(in: trial).isEmpty
            }
        }
    }

    static func hasMove(_ panes: [Pane]) -> Bool { moves(in: panes).contains { _ in true } }
}
