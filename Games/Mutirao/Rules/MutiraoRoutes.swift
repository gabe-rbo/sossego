import SuiteCore

extension MutiraoRules.State {
    /// O caminho mais curto de quem decide até uma cidade, sem gastar cartas: por ligações e de posto a posto.
    public func route(to goal: City) -> [MutiraoRules.Move]? {
        guard let seat = decider else { return nil }
        let start = places[seat], reach = roles[seat] == .driver ? 2 : 1
        var cameFrom: [City: (City, MutiraoRules.Move)] = [:], edge = [start]
        while !edge.isEmpty, cameFrom[goal] == nil, goal != start {
            var next: [City] = []
            for city in edge {
                func visit(_ other: City, _ move: MutiraoRules.Move) {
                    guard other != start, cameFrom[other] == nil else { return }
                    cameFrom[other] = (city, move)
                    next.append(other)
                }
                for step in 1...reach { for other in City.all where city.distance(to: other) == step { visit(other, .drive(other)) } }
                if hasPost(city) { for other in posts where other != city { visit(other, .shuttle(other)) } }
            }
            edge = next
        }
        var moves: [MutiraoRules.Move] = [], city = goal
        while city != start {
            guard let (previous, move) = cameFrom[city] else { return nil }
            moves.append(move)
            city = previous
        }
        return moves.reversed()
    }
}
