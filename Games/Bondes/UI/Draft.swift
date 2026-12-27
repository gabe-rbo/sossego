import ArcadeKit
import BondesRules

/// Um traçado em andamento. Só vira jogada quando o jogador solta.
struct Draft: Equatable {
    let line: Int
    private(set) var stops: [Int]
    private(set) var isLoop: Bool
    /// Ao puxar o meio de um trecho: tudo antes e depois dele, que não muda.
    private let head: [Int]
    private let tail: [Int]
    private let wasLoop: Bool
    var pointer: Vector
    /// Ponto em que o ponteiro está. Só a entrada em um ponto conta, não a permanência.
    private(set) var inside: Int?
    /// Ponto recusado por falta de ponte.
    private(set) var blocked: Int?

    /// Linha nova, a partir de um ponto.
    init(line: Int, from stop: Int, at pointer: Vector) {
        self.init(line: line, stops: [stop], isLoop: false, head: [], tail: [], pointer: pointer, inside: stop)
    }

    /// Prolonga uma linha por uma das pontas.
    init(line: Int, extending route: Line, fromStart: Bool, inside: Int?, at pointer: Vector) {
        self.init(line: line, stops: fromStart ? route.stops.reversed() : route.stops, isLoop: false, head: [], tail: [],
                  pointer: pointer, inside: inside)
    }

    /// Puxa o trecho que sai da posição `segment`.
    init(line: Int, pulling route: Line, segment: Int, at pointer: Vector) {
        let cut = segment + 1
        self.init(line: line, stops: route.stops, isLoop: route.isLoop, head: Array(route.stops[..<cut]),
                  tail: Array(route.stops[cut...]), pointer: pointer, inside: nil)
    }

    private init(line: Int, stops: [Int], isLoop: Bool, head: [Int], tail: [Int], pointer: Vector, inside: Int?) {
        self.line = line
        self.stops = stops
        self.isLoop = isLoop
        self.head = head
        self.tail = tail
        wasLoop = isLoop
        self.pointer = pointer
        self.inside = inside
    }

    var isPulling: Bool { !head.isEmpty }

    /// De onde sai o trilho solto até o ponteiro.
    var anchors: [Int] {
        guard isPulling else { return isLoop ? [] : [stops[stops.count - 1]] }
        let middle = stops.count - head.count - tail.count
        let before = middle > 0 ? stops[head.count + middle - 1] : head[head.count - 1]
        return [before, tail.first ?? head[0]]
    }

    enum Change { case none, added, removed, blocked }

    /// O ponteiro entrou em `stop`, ou saiu de todos.
    mutating func enter(_ stop: Int?, in state: BondesState) -> Change {
        guard stop != inside else { return .none }
        inside = stop
        blocked = nil
        guard let stop else { return .none }
        let old = (stops, isLoop)
        isPulling ? pull(over: stop) : extend(to: stop)
        guard old != (stops, isLoop) else { return .none }
        let change: Change = stops.count > old.0.count || isLoop && !old.1 ? .added : .removed
        if stops.count > 1, BondesRules.problem(line: line, stops: stops, isLoop: isLoop, in: state) != nil {
            (stops, isLoop) = old
            blocked = stop
            return .blocked
        }
        return change
    }

    private mutating func extend(to stop: Int) {
        // Passar do ponto e voltar, ou cruzar a própria ponta, não muda nada: só recuar até o ponto anterior
        // encolhe a linha.
        if isLoop {
            if stop == stops[stops.count - 1] { isLoop = false }
        } else if stop == stops[stops.count - 1] {
            return
        } else if stop == stops[0], stops.count > 2 {
            isLoop = true
        } else if stops.count > 1, stop == stops[stops.count - 2] {
            stops.removeLast()
        } else if !stops.contains(stop) {
            stops.append(stop)
        }
    }

    private mutating func pull(over stop: Int) {
        var middle = Array(stops[head.count..<(stops.count - tail.count)])
        let back = middle.count > 1 ? [middle[middle.count - 2]] : [head[head.count - 1], tail.first ?? head[0]]
        if !middle.isEmpty, back.contains(stop) {
            middle.removeLast()
        } else if !stops.contains(stop) {
            middle.append(stop)
        } else {
            return
        }
        stops = head + middle + tail
    }

    /// O que mandar para as regras. Uma linha encolhida até um ponto só é apagada.
    var input: BondesInput { .setRoute(line: line, stops: stops.count > 1 ? stops : [], isLoop: isLoop) }
}
