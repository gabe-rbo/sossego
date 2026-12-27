import SuiteCore

/// Pensa uma vez inteira: imagina ataques em sequência, com a chance exata de cada um, e compara com parar.
struct Planner {
    struct Attack: Equatable {
        var from: Int
        var to: Int
    }

    let judge: Judge
    /// Quantos ataques comparar em cada passo da sequência.
    let widths: [Int]
    private let world: World
    private let seat: Int8

    init(judge: Judge, widths: [Int]) {
        self.judge = judge
        self.widths = widths
        world = judge.world
        seat = Int8(judge.seat)
    }

    // MARK: Ataque

    /// A melhor sequência a partir daqui: o primeiro ataque, ou `nil` para parar, e quanto ela vale.
    func attack(on board: Board) -> (attack: Attack?, value: Float) {
        search(board, step: 0)
    }

    /// O valor de cada primeiro ataque possível, do melhor ao pior.
    func options(on board: Board, limit: Int) -> [(attack: Attack, value: Float)] {
        promising(board, limit).map { ($0.attack, weigh($0, step: 1)) }.sorted { $0.1 > $1.1 }
    }

    private struct Try {
        var attack: Attack
        var chance: Float
        var won: Board
        var wonValue: Float
        var lostValue: Float
        var score: Float
    }

    private func search(_ board: Board, step: Int) -> (attack: Attack?, value: Float) {
        var best: (attack: Attack?, value: Float) = (nil, judge.value(board))
        guard step < widths.count, best.value < Judge.victory else { return best }
        for option in promising(board, widths[step]) {
            let value = weigh(option, step: step + 1)
            if value > best.value { best = (option.attack, value) }
        }
        return best
    }

    private func weigh(_ option: Try, step: Int) -> Float {
        option.chance * max(option.wonValue, search(option.won, step: step).value) + (1 - option.chance) * option.lostValue
    }

    private func promising(_ board: Board, _ limit: Int) -> [Try] {
        var found: [Try] = []
        for from in board.owner.indices where board.owner[from] == seat && board.troops[from] > 1 {
            for to in world.neighbors[from] where board.owner[to] != seat {
                let attack = Int(board.troops[from]), defense = Int(board.troops[to]), chance = judge.odds.chance(attack, defense)
                guard chance > 0.3 else { continue }
                var lost = board
                lost.troops[from] = 1
                lost.troops[to] = Int16(judge.odds.defenders(attack, defense))
                let lostValue = judge.value(lost)
                let (won, wonValue) = conquered(board, from, to, survivors: judge.odds.survivors(attack, defense))
                found.append(Try(attack: Attack(from: from, to: to), chance: chance, won: won, wonValue: wonValue, lostValue: lostValue,
                                 score: chance * wonValue + (1 - chance) * lostValue))
            }
        }
        found.sort { ($0.score, $1.attack.from, $1.attack.to) > ($1.score, $0.attack.from, $0.attack.to) }
        return Array(found.prefix(limit))
    }

    /// Depois de conquistar, leva o máximo ou o mínimo, o que parecer melhor.
    private func conquered(_ board: Board, _ from: Int, _ to: Int, survivors: Int) -> (Board, Float) {
        let spare = survivors - 1, limits = judge.options.limitsAdvance
        let most = limits ? min(spare, 3) : spare, least = limits ? 1 : min(spare, 3)
        var many = board
        many.hasConquered = true
        many.owner[to] = seat
        many.troops[to] = Int16(most)
        many.troops[from] = Int16(survivors - most)
        let manyValue = judge.value(many)
        guard most > least else { return (many, manyValue) }
        var few = many
        few.troops[to] = Int16(least)
        few.troops[from] = Int16(survivors - least)
        let fewValue = judge.value(few)
        return manyValue >= fewValue ? (many, manyValue) : (few, fewValue)
    }

    // MARK: Tropas

    /// Onde pôr `count` tropas entre `places`. Dividir entre dois lugares não rendeu nada nas partidas medidas.
    func placement(of count: Int, among places: [Int], on board: Board, attacks: Bool, noise: () -> Float) -> (place: Int, count: Int) {
        func worth(_ place: Int) -> Float {
            var next = board
            next.troops[place] += Int16(count)
            return attacks ? attack(on: next).value : judge.value(next)
        }
        // A conta completa é cara: primeiro uma rápida escolhe quem merece.
        let quick = Planner(judge: judge, widths: attacks ? [3, 1] : [])
        let ranked = places.map { place -> (Int, Float) in
            var next = board
            next.troops[place] += Int16(count)
            return (place, quick.attack(on: next).value)
        }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }.prefix(7).map(\.0)
        var best = (place: ranked[0], count: count), top = -Float.infinity
        for place in ranked {
            let value = worth(place) + noise()
            if value > top { (best, top) = ((place, count), value) }
        }
        return best
    }

    // MARK: Remanejar

    /// A melhor movimentação entre terras próprias, ou `nil` se nenhuma ajuda.
    func redeployment(on board: Board, table: ContendaTable, noise: () -> Float) -> ContendaMove? {
        let start = judge.value(board)
        var best: ContendaMove?, top = start + 0.02
        for from in board.owner.indices where board.owner[from] == seat {
            let movable = table.movable(from)
            guard movable > 0 else { continue }
            let targets = judge.options.redeploy == .neighbors ? world.neighbors[from].filter { board.owner[$0] == seat } : table.reach(from).sorted().filter { $0 != from }
            for to in targets {
                for count in Set([movable, (movable + 1) / 2]).sorted() {
                    var next = board
                    next.troops[from] -= Int16(count)
                    next.troops[to] += Int16(count)
                    let value = judge.value(next) + march(board, from, to, count) + noise()
                    if value > top || value == top && count > 1 { (best, top) = (.redeploy(from: from, to: to, count: count), value) }
                }
            }
        }
        return best
    }

    /// Um empurrão para as tropas do interior andarem na direção da divisa mais próxima.
    private func march(_ board: Board, _ from: Int, _ to: Int, _ count: Int) -> Float {
        let here = distance(board, from), there = distance(board, to)
        return Float(here - there) * Float(count) * 0.02
    }

    private func distance(_ board: Board, _ start: Int) -> Int {
        var seen: Set<Int> = [start], ring = [start], steps = 0
        while !ring.isEmpty, steps < 6 {
            if ring.contains(where: { world.neighbors[$0].contains { board.owner[$0] != seat } }) { return steps }
            ring = ring.flatMap { world.neighbors[$0] }.filter { seen.insert($0).inserted }
            steps += 1
        }
        return steps
    }
}
