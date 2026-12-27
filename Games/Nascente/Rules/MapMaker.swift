import SuiteCore

/// Um mapa novo, com começos parecidos: toda capital tem as mesmas seis casas em volta, em outra ordem, e uma
/// nascente a três casas.
struct MapMaker {
    let grid: HexGrid
    var terrain: [Terrain]
    var goods: [Goods]
    var capitals: [Int] = []
    var springs: [Int] = []

    /// O que cerca toda capital.
    private static let ring: [(Terrain, Goods)] = [(.field, .fruit), (.field, .soil), (.field, .none), (.wood, .game), (.hill, .ore), (.water, .fish)]
    /// Distância mínima entre vilas, para os territórios não se cobrirem.
    static let spacing = 3

    init(options: NascenteOptions, random: inout SeededGenerator) throws {
        let grid = options.grid
        // Vários mapas, e fica o de começos mais iguais.
        var best: MapMaker?, least = Int.max, drawn = 0
        var gap = 7
        // Onde quase nada cabe, contenta-se com menos mapas para escolher.
        for turn in 1...3000 where drawn < (turn < 150 ? 12 : 1) {
            try Task.checkCancellation()
            var map = MapMaker(blank: grid)
            // Começa pedindo capitais bem longe umas das outras, e cede aos poucos onde não cabem.
            guard let seats = map.placeCapitals(options.players, gap: gap, &random) else {
                gap = max(4, gap - 1)
                continue
            }
            if turn % 15 == 0, drawn == 0 { gap = max(4, gap - 1) }
            guard map.draw(around: seats, &random) else { continue }
            drawn += 1
            let score = map.unfairness
            if score < least { (best, least) = (map, score) }
        }
        guard let best else { throw NascenteError.badOptions }
        self = best
    }

    private init(blank grid: HexGrid) {
        self.grid = grid
        terrain = Array(repeating: .field, count: grid.count)
        goods = Array(repeating: .none, count: grid.count)
    }

    private mutating func draw(around seats: [Int], _ random: inout SeededGenerator) -> Bool {
        capitals = seats
        // Uma nascente perto de cada capital, e as outras onde couberem.
        for capital in capitals {
            let near = grid.disk(capital, 3).filter { tile in
                grid.distance(tile, capital) == 3 && isFree(tile) && capitals.allSatisfy { $0 == capital || grid.distance($0, tile) > 3 }
            }
            guard let spring = random.element(of: near) else { return false }
            springs.append(spring)
        }
        let wanted = grid.count / 12 - seats.count
        for tile in random.shuffled(0..<grid.count) where springs.count < wanted && isFree(tile) { springs.append(tile) }

        paint(&random)
        for site in capitals + springs { (terrain[site], goods[site]) = (.field, .none) }
        for spring in springs { goods[spring] = .spring }
        for capital in capitals {
            for (tile, face) in zip(grid.neighbors[capital], random.shuffled(Self.ring)) { (terrain[tile], goods[tile]) = face }
        }
        connect()
        scatter(&random)
        return true
    }

    private func isFree(_ tile: Int) -> Bool {
        grid.margin(tile) >= 1 && (capitals + springs).allSatisfy { grid.distance($0, tile) >= Self.spacing }
    }

    /// Entre muitos sorteios, um que afasta as capitais sem deixar nenhuma no meio das outras. É o que mais pesa: sem
    /// este cuidado, em 600 partidas simuladas a três, quem vencia tinha começado mais longe dos outros em 81%.
    private func placeCapitals(_ players: Int, gap: Int, _ random: inout SeededGenerator) -> [Int]? {
        let inside = (0..<grid.count).filter { grid.margin($0) >= 1 }
        var best: [Int]?, top = Int.min
        for _ in 0..<400 {
            var seats: [Int] = []
            while seats.count < players {
                let tile = random.element(of: inside)!
                if !seats.contains(tile) { seats.append(tile) }
            }
            let gaps = seats.map { a in seats.filter { $0 != a }.map { grid.distance(a, $0) } }
            let near = gaps.map { $0.min()! }, all = gaps.map { $0.reduce(0, +) }
            guard near.min()! >= gap else { continue }
            let score = near.min()! * 2 - (near.max()! - near.min()!) * 4 - (all.max()! - all.min()!) * 6
            if score > top { (best, top) = (seats, score) }
        }
        return best
    }

    /// Manchas de mata, serra e água.
    private mutating func paint(_ random: inout SeededGenerator) {
        for tile in terrain.indices {
            let roll = random.int(below: 100)
            terrain[tile] = roll < 50 ? .field : roll < 74 ? .wood : roll < 90 ? .hill : .water
        }
        // Cada casa às vezes copia uma vizinha: juntam-se em manchas.
        for tile in random.shuffled(0..<grid.count) where random.chance(2, in: 5) {
            terrain[tile] = terrain[random.element(of: grid.neighbors[tile])!]
        }
    }

    /// Campo e mata precisam ligar todas as vilas: a serra pede um saber, e a água não se atravessa.
    private mutating func connect() {
        let sites = capitals + springs
        var ringed = TileSet()
        for capital in capitals { for tile in grid.neighbors[capital] { ringed.insert(tile) } }
        func toll(_ tile: Int) -> Int { terrain[tile] == .field || terrain[tile] == .wood ? 0 : ringed.contains(tile) ? 1000 : 1 }
        for site in sites.dropFirst() {
            // O caminho que muda menos casas.
            var cost = Array(repeating: Int.max, count: grid.count), from = cost, open: Set<Int> = [sites[0]]
            cost[sites[0]] = 0
            while let tile = open.min(by: { (cost[$0], $0) < (cost[$1], $1) }) {
                open.remove(tile)
                for next in grid.neighbors[tile] where cost[tile] + toll(next) < cost[next] {
                    (cost[next], from[next]) = (cost[tile] + toll(next), tile)
                    open.insert(next)
                }
            }
            var tile = site
            while tile != sites[0] {
                if toll(tile) > 0 { terrain[tile] = .field }
                tile = from[tile]
            }
        }
    }

    /// Bens a até duas casas de uma vila, onde um território pode chegar.
    private mutating func scatter(_ random: inout SeededGenerator) {
        for tile in terrain.indices where goods[tile] == .none {
            guard !capitals.contains(tile), !capitals.contains(where: { grid.distance($0, tile) == 1 }),
                  (capitals + springs).contains(where: { grid.distance($0, tile) <= 2 }) else { continue }
            let roll = random.int(below: 100)
            goods[tile] = switch terrain[tile] {
            case .field: roll < 20 ? .fruit : roll < 42 ? .soil : .none
            case .wood: roll < 38 ? .game : .none
            case .hill: roll < 42 ? .ore : .none
            case .water: roll < 55 ? .fish : .none
            case .unknown: .none
            }
        }
        // Nenhuma vila nasce sem ter o que colher.
        for spring in springs {
            let around = grid.neighbors[spring]
            for tile in random.shuffled(around) where around.count(where: { goods[$0] != .none }) < 2 && goods[tile] == .none {
                goods[tile] = switch terrain[tile] {
                case .field: .fruit
                case .wood: .game
                case .hill: .ore
                case .water: .fish
                case .unknown: .none
                }
            }
        }
    }

    /// Diferença entre o melhor começo e o pior: nascentes ao alcance, bens por perto e distância dos outros.
    private var unfairness: Int {
        let scores = capitals.map { capital in
            springs.reduce(0) { $0 + max(0, 8 - grid.distance($1, capital)) * 3 }
                + goods.indices.count { goods[$0] != .none && grid.distance($0, capital) <= 4 }
                + capitals.reduce(0) { $0 + grid.distance($1, capital) * 8 }
        }
        return scores.max()! - scores.min()!
    }
}
