import SuiteCore

extension CoroaState {
    /// O caminho mais curto até uma casa, sem passar por escadas nem saídas. Se há alguém ou alguma coisa nela,
    /// o último passo é para virar de frente. `nil` se não dá para chegar.
    public func route(to goal: GridPoint) -> [GridDirection]? {
        let size = chart.size, start = spot.point
        guard goal != start, size.contains(goal), !isBlocked(goal) || thing(at: goal) != nil else { return nil }
        var arrival = [GridDirection?](repeating: nil, count: size.count)
        var queue = [start], head = 0
        while head < queue.count {
            let point = queue[head]
            head += 1
            for direction in GridDirection.allCases {
                let next = point.moved(direction)
                guard size.contains(next), next != start, arrival[size.index(next)] == nil else { continue }
                if next == goal {
                    var path = [direction], back = point
                    while back != start, let step = arrival[size.index(back)] {
                        path.append(step)
                        back = back.moved(step.opposite)
                    }
                    return path.reversed()
                }
                guard !isBlocked(next), thing(at: next) == nil else { continue }
                arrival[size.index(next)] = direction
                queue.append(next)
            }
        }
        return nil
    }
}
