/// Quem alimenta quem, tirado só da planta: nunca da ordem em que ela foi construída. Refeito a cada mudança e
/// fora do arquivo salvo.
struct Wiring: Sendable {
    /// De onde uma casa pode puxar: a casa vizinha, o lugar da peça nela e o lugar em que ela entra aqui.
    struct Feed: Sendable {
        let source: Int
        let slot: Int
        let target: Int
        /// Lado absoluto por onde entra.
        let side: Int
    }

    private(set) var isReady = false
    /// Casas ocupadas, de quem recebe para quem manda.
    private(set) var order: [Int] = []
    private(set) var feeds: [[Feed]] = []
    /// A outra boca de cada túnel, ou -1.
    private(set) var partner: [Int] = []

    mutating func reset() { isReady = false }

    mutating func rebuild(_ machines: [Machine], _ facing: [UInt8]) {
        partner = Array(repeating: -1, count: Plan.count)
        feeds = Array(repeating: [], count: Plan.count)
        var targets = Array(repeating: [Int](), count: Plan.count)

        for cell in machines.indices where machines[cell] == .tunnelIn {
            guard let far = Self.exit(of: cell, machines, facing) else { continue }
            partner[cell] = far
            partner[far] = cell
            feeds[far].append(Feed(source: cell, slot: 1, target: 0, side: (Int(facing[cell]) + 2) & 3))
            targets[cell].append(far)
        }
        for cell in machines.indices {
            let machine = machines[cell]
            for entrance in machine.entrances {
                let side = (Int(facing[cell]) + entrance) & 3
                guard let source = Plan.neighbor(cell, side) else { continue }
                let from = machines[source], toward = (side + 2 - Int(facing[source])) & 3
                guard let exit = from.exits.firstIndex(of: toward) else { continue }
                let slot = switch from {
                case .belt, .tunnelOut: 1
                case .splitter: 0
                default: 2 + exit
                }
                let target = switch machine {
                case .press: entrance == 3 ? 0 : 1
                case .mixer: entrance == 3 ? 0 : 1
                case .glazer: entrance == 2 ? 0 : 1
                default: 0
                }
                feeds[cell].append(Feed(source: source, slot: slot, target: target, side: side))
                targets[source].append(cell)
            }
        }

        // Pós-ordem: cada casa depois das que recebem dela. Um círculo se abre na casa de menor número.
        order = []
        var visited = Array(repeating: false, count: Plan.count)
        for start in machines.indices where machines[start] != .empty && !visited[start] {
            var stack = [(start, 0)]
            visited[start] = true
            while let (cell, next) = stack.last {
                if next < targets[cell].count {
                    stack[stack.count - 1].1 += 1
                    let target = targets[cell][next]
                    if !visited[target] {
                        visited[target] = true
                        stack.append((target, 0))
                    }
                } else {
                    order.append(cell)
                    stack.removeLast()
                }
            }
        }
        isReady = true
    }

    /// A primeira boca de saída no mesmo sentido, a não ser que outra entrada apareça antes.
    static func exit(of cell: Int, _ machines: [Machine], _ facing: [UInt8]) -> Int? {
        var at = cell
        for _ in 0...Plan.tunnelReach {
            guard let next = Plan.neighbor(at, Int(facing[cell])) else { return nil }
            at = next
            guard facing[at] == facing[cell] else { continue }
            if machines[at] == .tunnelOut { return at }
            if machines[at] == .tunnelIn { return nil }
        }
        return nil
    }
}

extension Wiring: Equatable {
    static func == (a: Wiring, b: Wiring) -> Bool { true }
}
