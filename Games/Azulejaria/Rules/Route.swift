/// Um traço de esteiras, casa a casa, do jeito que o ponteiro passou.
///
/// O traço vira para acompanhar a mão, passa por baixo do que encontra e se liga ao que está nas pontas.
/// Ele nunca muda para onde vai uma esteira que já leva a algum lugar.
public struct Route: Equatable, Sendable {
    public private(set) var cells: [Int]

    public init(from cell: Int) { cells = [cell] }

    /// Leva a ponta até `cell`: primeiro o lado mais longo, depois o outro. Voltar sobre o traço o encurta.
    public mutating func move(to cell: Int) {
        guard let last = cells.last, last != cell else { return }
        let (x, y) = Plan.position(last), (toX, toY) = Plan.position(cell)
        let across = Array(repeating: toX > x ? 0 : 2, count: abs(toX - x)), down = Array(repeating: toY > y ? 1 : 3, count: abs(toY - y))
        for side in across.count >= down.count ? across + down : down + across {
            let next = Plan.neighbor(cells[cells.count - 1], side)!
            if let index = cells.firstIndex(of: next) { cells.removeSubrange((index + 1)...) } else { cells.append(next) }
        }
    }

    /// O mesmo traço com cada escadinha, o rastro de um arrasto na diagonal, trocada por uma curva só.
    private var smoothed: Route {
        var runs: [(side: Int, length: Int)] = []
        for side in sides {
            if runs.last?.side == side { runs[runs.count - 1].length += 1 } else { runs.append((side, 1)) }
        }
        var result = Route(from: cells[0]), index = 0
        func go(_ side: Int, _ length: Int) {
            for _ in 0..<length { result.cells.append(Plan.neighbor(result.cells.last!, side)!) }
        }
        while index < runs.count {
            // Uma escadinha: dois ou mais degraus curtos seguidos, sempre nas mesmas duas direções.
            var end = index + 1
            while end < runs.count, end == index + 1 || runs[end].side == runs[end - 2].side, runs[end].length <= 2 { end += 1 }
            if end - index >= 3 {
                if end < runs.count, runs[end].side == runs[end - 2].side { end += 1 }
                let stairs = runs[index..<end], a = runs[index].side, b = runs[index + 1].side
                func total(_ side: Int) -> Int { stairs.filter { $0.side == side }.reduce(0) { $0 + $1.length } }
                // O primeiro e o último sentido ficam: deles depende o lado por onde o traço sai e chega.
                let tail = stairs.last!.side == a ? stairs.last!.length : 0
                go(a, total(a) - tail)
                go(b, total(b))
                go(a, tail)
                index = end
            } else {
                go(runs[index].side, runs[index].length)
                index += 1
            }
        }
        // A curva pode cair sobre outra parte do traço: aí vale o caminho da mão.
        return Set(result.cells).count == result.cells.count ? result : self
    }

    public enum Problem: Equatable, Sendable {
        /// Há algo no caminho e não dá para passar por baixo.
        case blocked
        /// Longe demais, ou outro túnel no meio.
        case tunnelTooLong
        /// A esteira do começo já leva a outro lugar.
        case needsSplitter
        case noExit, noEntrance
    }

    public struct Draft: Equatable, Sendable {
        public var placements: [Placement] = []
        public var problem: Problem?
        /// Casa em que o traço esbarrou.
        public var culprit: Int?
        var hasTunnel: Bool { placements.contains { $0.machine == .tunnelIn } }
    }

    /// Lado de cada casa para a próxima.
    private var sides: [Int] {
        zip(cells, cells.dropFirst()).map { cell, next in (0..<4).first { Plan.neighbor(cell, $0) == next }! }
    }

    /// As obras que o traço pede. A curva limpa tem preferência, a não ser que esbarre em algo.
    public func draft(in state: AzulejariaState, facing: Int) -> Draft {
        let clean = smoothed
        let draft = clean.exactDraft(in: state, facing: facing)
        guard clean != self, draft.problem != nil || draft.hasTunnel else { return draft }
        let exact = exactDraft(in: state, facing: facing)
        // Quem contornou algo à mão não quer passar por baixo dele.
        return draft.problem != nil || exact.problem == nil && !exact.hasTunnel ? exact : draft
    }

    private func exactDraft(in state: AzulejariaState, facing: Int) -> Draft {
        guard let end = cells.last, cells.count > 1 else {
            return Draft(placements: [Placement(cells[0], .belt, facing: facing)])
        }
        let sides = sides
        var draft = Draft()
        func stop(_ problem: Problem, _ cell: Int) -> Draft {
            Draft(placements: draft.placements, problem: problem, culprit: cell)
        }

        let start = cells[0], first = sides[0]
        switch state.machines[start] {
        case .empty: draft.placements.append(Placement(start, .belt, facing: first))
        case .belt where state.facings[start] != first:
            if state.isConnected(start) { return stop(.needsSplitter, start) }
            draft.placements.append(Placement(start, .belt, facing: first))
        // Uma olaria ainda solta se vira para o traço.
        case .pottery where state.facings[start] != first && !state.isConnected(start):
            draft.placements.append(Placement(start, .pottery, facing: first))
        default: if !state.exits(start, toward: first) { return stop(.noExit, start) }
        }

        var index = 1
        while index < cells.count - 1 {
            let cell = cells[index], side = sides[index]
            if state.machines[cell] == .empty {
                draft.placements.append(Placement(cell, .belt, facing: side))
                index += 1
                continue
            }
            if state.machines[cell] == .belt, state.facings[cell] == side {
                index += 1
                continue
            }
            // Passa por baixo: a boca de entrada na casa anterior, a de saída na primeira livre em linha reta.
            var after = index
            while after < cells.count - 1, state.machines[cells[after]] != .empty, sides[after] == side { after += 1 }
            // Logo depois de sair de um túnel, este obstáculo entra no mesmo túnel, que fica mais longo.
            var entry = index - 1
            let isLonger = draft.placements.last.map { $0.machine == .tunnelOut && $0.cell == cells[entry] } ?? false
            if isLonger { entry = cells.firstIndex(of: draft.placements[draft.placements.count - 2].cell)! }
            guard state.tools.contains(.tunnelIn), sides[entry] == side, state.machines[cells[entry]] == .empty,
                  entry == 0 || sides[entry - 1] == side, state.machines[cells[after]] == .empty,
                  after == cells.count - 1 || sides[after] == side else { return stop(.blocked, cell) }
            let isClear = cells[(entry + 1)..<after].allSatisfy {
                state.facings[$0] != side || state.machines[$0] != .tunnelIn && state.machines[$0] != .tunnelOut
            }
            guard after - entry - 1 <= Plan.tunnelReach, isClear else { return stop(.tunnelTooLong, cell) }
            draft.placements.removeLast(isLonger ? 2 : 1)
            draft.placements += [Placement(cells[entry], .tunnelIn, facing: side), Placement(cells[after], .tunnelOut, facing: side)]
            if after == cells.count - 1 { return draft }
            index = after + 1
        }

        if state.machines[end] == .empty {
            draft.placements.append(Placement(end, .belt, facing: sides[sides.count - 1]))
        } else if !state.enters(end, from: sides[sides.count - 1] + 2) {
            return stop(.noEntrance, end)
        }
        return draft
    }
}

/// As casas por onde a borracha ou uma máquina passou, sem cortar as voltas.
public struct Trail: Equatable, Sendable {
    public private(set) var cells: [Int]
    private var last: Int

    public init(from cell: Int) { (cells, last) = ([cell], cell) }

    public mutating func move(to cell: Int) {
        var step = Route(from: last)
        step.move(to: cell)
        for passed in step.cells where !cells.contains(passed) { cells.append(passed) }
        last = cell
    }
}

extension AzulejariaState {
    /// Sai alguma coisa desta casa pelo lado `side`?
    public func exits(_ cell: Int, toward side: Int) -> Bool {
        machines[cell].exits.contains((side - Int(facings[cell])) & 3)
    }

    /// Entra alguma coisa nesta casa pelo lado `side`?
    public func enters(_ cell: Int, from side: Int) -> Bool {
        machines[cell].entrances.contains((side - Int(facings[cell])) & 3)
    }

    /// A frente desta esteira já entrega a alguém.
    func isConnected(_ cell: Int) -> Bool {
        Plan.neighbor(cell, Int(facings[cell])).map { enters($0, from: Int(facings[cell]) + 2) } ?? false
    }
}

extension Machine {
    /// Lados por onde sai e entra, relativos à frente, para o desenho.
    public var outlets: [Int] { exits }
    public var inlets: [Int] { entrances }
}
